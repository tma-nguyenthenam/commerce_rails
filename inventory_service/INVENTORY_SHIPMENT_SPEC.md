# Inventory and Shipment Services: Specification

Scope: online device store, one physical warehouse, new devices only, domestic parcel delivery, manual supplier receiving (no ASN), no serial or lot tracking, no store returns, no COD, no transfers. Staff: one to two people per warehouse, with many concurrent users at peak.

---

## 1. System context

| Concern | Owner |
|---|---|
| Product name, price, images, category, customer, cart, order header | Web (Rails) |
| Item handling data (SKU, weight, dimensions), stock by location, receiving, picking, packing | Inventory (Sinatra + ActiveRecord) |
| Carrier booking, labels, pickup, tracking events | Shipment (Sinatra + ActiveRecord) |
| Customer-facing tracking view | Web (projection from events) |

Rules that apply across services:

- Each service owns its database. No cross-database foreign keys. References are plain IDs (`order_id`, `product_id`, `sku`, `shipment_ref`).
- `sku` is the shared product key.
- Communication is via Kafka with Karafka. Every service publishes through an outbox table and consumes through an inbox table.
- Every consumer is idempotent. Duplicate messages must not change state twice.
- Money is stored as integer minor units (`*_cents`) with `currency char(3)`. Inventory does not store prices.
- Timestamps are stored in UTC. Display in the warehouse timezone.

---

## 2. Glossary

| Term | Meaning |
|---|---|
| Item | A SKU as handled in the warehouse (dimensions, weight, unit) |
| Location | A place in a warehouse: zone, aisle, bin, receiving dock, staging, packing, quarantine, shipping dock |
| Balance | Quantity of one item at one location in one stock status |
| Stock status | `available`, `allocated`, `damaged`, `quarantine`, `in_transit` |
| Movement | One append-only ledger row describing a stock change |
| Inbound shipment | A supplier purchase order expected at the warehouse |
| Fulfillment order | The pick and pack job for one web order at one warehouse |
| Allocation | Specific stock promised to a fulfillment line |
| Package | One physical parcel created during packing |
| Shipment | One carrier dispatch for one fulfillment order (may contain several packages) |
| Tracking number | Carrier-issued number the customer writes on the parcel label |

---

## 3. Inventory service

### 3.1 Tables

| Table | Key columns | Constraints and notes |
|---|---|---|
| `warehouses` | code (unique), name, timezone, active | One physical warehouse for now |
| `locations` | warehouse_id, parent_id, code, location_type, status | Unique (warehouse_id, code). Parent must be in the same warehouse. Types: zone, aisle, bin, receiving_dock, staging, packing, quarantine, shipping_dock. Status: active, blocked |
| `items` | sku (unique), product_id, name, unit_of_measure, weight_g, length_mm, width_mm, height_mm, tracking_type, requires_expiry, status | `tracking_type` = `none` only for now. Unit: each, box, kg. Status: active, discontinued |
| `inventory_balances` | item_id, location_id, stock_status, quantity, lock_version | Unique (item_id, location_id, stock_status). `quantity >= 0`. Optimistic locking |
| `stock_movements` | item_id, from_location_id, to_location_id, from_status, to_status, quantity, movement_type, reference_type, reference_id, created_by, created_at | Append-only. `quantity > 0`. Must have a from or to location. No `updated_at` |
| `inbound_shipments` | reference (unique), supplier_name, warehouse_id, status, expected_at, received_at, notes | Status: expected, receiving, received, closed |
| `inbound_lines` | inbound_shipment_id, item_id, expected_quantity, received_quantity, damaged_quantity, notes | Unique (shipment, item). `received + damaged <= expected` |
| `fulfillment_orders` | order_id, warehouse_id, status, shipment_ref (uuid), packed_at, shipped_at | Unique (order_id, warehouse_id). Status: pending, allocated, picking, packed, ready_to_ship, shipped, cancelled |
| `fulfillment_lines` | fulfillment_order_id, item_id, quantity_requested, quantity_allocated, quantity_picked, quantity_packed | Unique (order, item). `packed <= picked <= allocated <= requested` |
| `allocations` | fulfillment_line_id, balance_id, quantity, status, expires_at | Status: allocated, picked, packed, shipped, released |
| `fulfillment_packages` | fulfillment_order_id, package_number, length_mm, width_mm, height_mm, weight_g | Unique (order, package_number) |
| `fulfillment_package_items` | fulfillment_package_id, item_id, quantity | Unique (package, item) |
| `outbox_events` | id (uuid), aggregate_type, aggregate_id, event_type, payload (jsonb), published_at | Partial index on unpublished rows |
| `inbox_events` | event_id (uuid), consumer, processed_at | Unique (event_id, consumer) |

Movement types allowed: `opening_balance`, `receipt`, `putaway`, `allocate`, `deallocate`, `pick`, `pack`, `ship`, `transfer`, `damage`, `return`, `quarantine`.

Known gap: there is no `adjustment` or `cycle_count` movement type yet. Quantity corrections are made directly on `inventory_balances` until adjustment logging is added.

### 3.2 Business rules

**Stock integrity**

1. A balance is changed only through `increase!` or `decrease!` on `InventoryBalance`, inside a transaction that also writes a movement row.
2. Quantities never go negative. Attempting to decrease below zero raises an error, and the transaction is rolled back.
3. Concurrent updates to the same balance are detected through `lock_version`. The caller retries once, then reports a conflict to the user.
4. A balance row is created on first receipt into a location and status (`find_or_create_by!`). The unique index prevents duplicates.

### 3.3 Folder structure
```
inventory/
├── Gemfile
├── Rakefile
├── config.ru
├── config/
│   ├── database.yml
│   └── karafka.rb
├── db/
│   └── migrate/              # the migrations from last step
├── app/
│   ├── app.rb                # Sinatra::Base, mounts routes
│   ├── helpers/
│   │   └── view_helpers.rb
│   ├── models/               # ActiveRecord models
│   │   ├── warehouse.rb
│   │   ├── location.rb
│   │   ├── item.rb
│   │   ├── inventory_balance.rb
│   │   ├── stock_movement.rb
│   │   ├── inbound_shipment.rb
│   │   └── inbound_line.rb
│   ├── services/             # business logic, called by routes and consumers
│   │   ├── inventory/
│   │   │   └── receive_stock.rb
│   │   └── fulfillment/      # pick, pack, allocate (later)
│   ├── routes/               # one Sinatra::Base subclass per area
│   │   ├── receiving.rb
│   │   ├── putaway.rb
│   │   └── fulfillment.rb
│   ├── consumers/            # Karafka consumers (order.placed, etc.)
│   └── views/
│       ├── layout.erb
│       ├── receiving/
│       │   ├── index.erb
│       │   └── show.erb
│       └── shared/
│           └── _scan_field.erb
└── public/
    ├── css/mobile.css
    └── js/scan.js            # focus scan field, submit on Enter
```
**Receiving**

5. An inbound line cannot receive more than its expected quantity. The check runs under a row lock on the line.
6. Good units go to `available` at the receiving dock. Damaged units go to `damaged` at the receiving dock.
7. The first receipt on an `expected` shipment moves it to `receiving`.
8. Closing a shipment (`closed`) is allowed only when every line is fully received or the staff member explicitly closes it with a short-received note.

**Putaway**

9. Stock moves from the receiving dock to a bin in one step per scan. Both `available` and `damaged` stock can be moved. Damaged stock is put away into a `quarantine` location, not a bin.
10. Putaway writes a `putaway` movement with both from and to locations.
11. Putaway to a `blocked` location is rejected.

**Allocation (order placed)**

12. Triggered by `order.placed` from web. Each web order line becomes a fulfillment line at one warehouse. For now there is one warehouse, so the whole order goes there.
13. Stock is picked from `available` balances in bins only. The receiving dock, quarantine, and staging are never allocated from.
14. Bin selection is FIFO by balance creation time, then by bin code.
15. If available quantity is less than requested, the fulfillment order is created with the allocated quantity so far and a backorder flag is raised (or the order is rejected, depending on the decision in section 7).
16. Each allocation moves quantity from `available` to `allocated` on the balance, and writes an `allocate` movement.
17. Allocation runs under `SELECT ... FOR UPDATE` on the candidate balances, in a stable order (by id), to avoid deadlocks.
18. Allocation is idempotent by order id. A second `order.placed` for the same order does nothing.

**Release**

19. Unpaid holds may carry `expires_at`. A scheduled job releases expired allocations (`allocated` back to `available`, writing a `deallocate` movement) and sets the fulfillment order to `cancelled` if no allocation remains.
20. Cancelling a web order before pick releases all its allocations.

**Picking**

21. A pick list is generated from the fulfillment order's allocations, grouped by bin.
22. Picking an allocation moves quantity from `allocated` at the bin to `allocated` at the packing location (or a status change to `picked`, implementation choice), and writes a `pick` movement.
23. Picked quantity cannot exceed allocated quantity.
24. Picking must scan the bin first. The app rejects a bin mismatch.

**Packing**

25. Packing is allowed only when every line has `picked = allocated = requested`, or the order is explicitly split (not in scope yet).
26. The packer creates one or more packages, enters dimensions and weight, and assigns item quantities to packages. Package item totals must equal picked quantities.
27. Packing writes a `pack` movement from `allocated` to a packed state and sets `quantity_packed`.
28. When packing is complete, the fulfillment order moves to `packed` and publishes `fulfillment.ready_to_ship`.

**Handover and ship confirmation**

29. The handover scan is for tracking only. It does not change stock.
30. Stock moves to `shipped` only when the shipment service publishes `shipment.picked_up`. Inventory then writes a `ship` movement, sets allocations to `shipped`, and sets the fulfillment order to `shipped`.
31. If the shipment is cancelled before pickup, inventory reverses packing: packed quantities return to `allocated`, packages are cleared, and the fulfillment order returns to `allocated` or `cancelled`.

**Manual adjustments**

32. Staff can correct a balance quantity with a reason code. The correction updates the balance under the same locking rules.
33. Until adjustment logging is added, the reason and user are stored in the app log only.

### 3.3 Inventory workflow

| Step | Trigger | Actor | Input page | Tables written | Output event |
|---|---|---|---|---|---|
| 0. Setup | Once | Admin | `/setup/locations` | warehouses, locations | none |
| 1. Item sync | `product.created` / `product.updated` | System | none | items | none |
| 1b. Item details | Manual | Admin | `/items/:sku/edit` | items | none |
| 2. Create inbound | Supplier order placed | Purchasing | `/receiving/new` | inbound_shipments, inbound_lines | none |
| 3. Receive | Boxes arrive | Receiver | `/receiving/:ref` | inbound_lines, stock_movements (receipt), inventory_balances | none |
| 4. Putaway | Stock at dock | Warehouse staff | `/putaway` | stock_movements (putaway), inventory_balances | none |
| 5. Allocate | `order.placed` | System | `/fulfillment` (monitor) | fulfillment_orders, fulfillment_lines, allocations, stock_movements (allocate), inventory_balances | `inventory.allocated` or `inventory.allocation_failed` |
| 6. Pick | Pick list ready | Picker | `/fulfillment/:id/pick` | allocations, fulfillment_lines, stock_movements (pick) | none |
| 7. Pack | Picking done | Packer | `/fulfillment/:id/pack` | fulfillment_packages, fulfillment_package_items, allocations, fulfillment_lines, stock_movements (pack) | `fulfillment.ready_to_ship` |
| 8. Handover | Carrier pickup | Dispatcher | `/dispatch` | fulfillment_orders.shipment_ref | none |
| 9. Ship confirm | `shipment.picked_up` | System | none | stock_movements (ship), allocations, fulfillment_orders, inventory_balances | none |
| 10. Expire holds | Scheduled job | System | none | allocations, stock_movements (deallocate), inventory_balances | none |
| 11. Adjust | Manual | Supervisor | `/adjustments/new` | inventory_balances | none |
| 12. Stock view | Any time | Anyone | `/stock` | none | none |

### 3.4 Status flows

**Inbound shipment:** expected → receiving → received → closed

**Fulfillment order:** pending → allocated → picking → packed → ready_to_ship → shipped
Side paths: any state before `shipped` → cancelled

**Allocation:** allocated → picked → packed → shipped
Side path: allocated or picked → released

**Balance (stock status):**

- available → allocated (allocate)
- allocated → available (deallocate or release)
- allocated → shipped (ship, leaves inventory)
- receiving dock available → bin available (putaway)
- available → damaged or quarantine (damage or quarantine movement)

### 3.5 Events

| Event | Direction | Payload (summary) | Action in inventory |
|---|---|---|---|
| `product.created` | in (web) | sku, name, product_id | create item |
| `product.updated` | in (web) | sku, name, product_id | update item name |
| `order.placed` | in (web) | order_id, lines[{sku, quantity}], warehouse code (optional) | create fulfillment order and allocate |
| `order.cancelled` | in (web) | order_id | release allocations, cancel fulfillment order |
| `shipment.picked_up` | in (shipment) | shipment_id, fulfillment_order_ref, picked_up_at | ship confirm (section 3.2 rule 30) |
| `shipment.cancelled` | in (shipment) | shipment_id, fulfillment_order_ref | reverse packing (rule 31) |
| `inventory.allocated` | out | order_id, status | web continues to payment |
| `inventory.allocation_failed` | out | order_id, lines with shortages | web informs customer or cancels |
| `fulfillment.ready_to_ship` | out | fulfillment_order_id, order_id, warehouse code, packages[{number, length_mm, width_mm, height_mm, weight_g, items[{sku, quantity, product_name}]}], destination reference | shipment service books carrier |

### 3.6 Input pages

| Page | Users | Input method | Notes |
|---|---|---|---|
| `/setup/locations` | Admin | Form or CSV import | Print bin labels |
| `/items/:sku/edit` | Admin | Form | Weight and dimensions needed for shipping |
| `/receiving/new` | Purchasing | Form | Enter PO number, supplier, expected lines |
| `/receiving/:ref` | Receiver | Mobile form, scanner for SKU and PO | Enter good and damaged quantities per line |
| `/putaway` | Warehouse staff | Scan bin, scan item | Quantity entry for non-serial items |
| `/fulfillment` | Supervisor | Read-only queue | Shows backorders and expired holds |
| `/fulfillment/:id/pick` | Picker | Mobile, scan bin, confirm item | Pick list grouped by bin |
| `/fulfillment/:id/pack` | Packer | Mobile, scan order tag, enter dimensions and weight | USB scale input |
| `/dispatch` | Dispatcher | Scan tracking barcode | Handover confirmation |
| `/adjustments/new` | Supervisor | Form with reason | Quantity correction |
| `/stock` | Anyone | Search by SKU or bin | Read-only |

---

## 4. Shipment service

### 4.1 Tables

| Table | Key columns | Constraints and notes |
|---|---|---|
| `carriers` | code (unique), name, api_base_url, webhook_secret (encrypted), supports_pickup, active | One row per carrier, including a simulator for development |
| `carrier_services` | carrier_id, code, name, max_weight_g, max_length_mm, active | Unique (carrier_id, code). Examples: standard, express |
| `addresses` | kind (warehouse or customer), contact_name, contact_phone, line1, line2, ward, district, province, postal_code, latitude, longitude | Domestic only. Warehouse addresses are reused across shipments |
| `shipments` | id (uuid), fulfillment_order_ref, order_id, carrier_service_id, origin_address_id, destination_address_id, destination_snapshot (jsonb), carrier_tracking_number (unique when set), carrier_shipment_ref, status, total_weight_g, currency, booked_at, picked_up_at, delivered_at, lock_version | Unique (fulfillment_order_ref). One shipment per fulfillment order |
| `shipment_packages` | shipment_id, package_number, length_mm, width_mm, height_mm, weight_g, carrier_package_ref, tracking_number (unique when set), label_format, label_url | Unique (shipment, package_number). Label files stored in object storage |
| `shipment_items` | shipment_package_id, sku, product_name, quantity | Manifest snapshot for disputes. `quantity > 0` |
| `pickup_requests` | id (uuid), carrier_id, warehouse_address_id, pickup_date, window_start, window_end, status, carrier_pickup_ref | Status: requested, confirmed, completed, cancelled, missed |
| `shipment_pickup_requests` | shipment_id, pickup_request_id | Join table. Unique (shipment, pickup_request) |
| `shipment_events` | shipment_id, shipment_package_id (nullable), carrier_event_code, status, location_text, occurred_at, received_at, raw_payload (jsonb) | Append-only. Unique (shipment, carrier_event_code, occurred_at) |
| `outbox_events` | as inventory | |
| `inbox_events` | as inventory | |

### 4.2 Business rules

**Booking**

1. On `fulfillment.ready_to_ship`, the service creates one shipment with its packages and items. A duplicate message for the same fulfillment order is ignored (unique constraint).
2. The destination address is copied into `destination_snapshot` at booking time. Later address edits on the web side do not change the shipment.
3. The carrier service is chosen from the order's shipping option. Weight and dimensions must fit `carrier_services` limits. If not, the booking fails and the shipment is marked for manual review.
4. Booking calls the carrier API. On success, the service stores `carrier_shipment_ref` and the tracking number for each package, sets status to `booked`, and publishes `shipment.booked`.
5. Booking failures are retried with backoff. After repeated failure, the shipment is flagged for staff. No partial booking is kept: if one package fails, the whole booking is rolled back at the carrier when possible.
6. Each package gets its own tracking number. The label is requested from the carrier and stored.

**Labels and handover**

7. Labels are printed by the packing area or dispatch desk. Printing does not change status. A label reprint is allowed and logged.
8. The customer writes the tracking number on the parcel label, and the parcel is handed to the carrier. The shipment service does not require a scan at handover, but dispatch can scan to confirm the parcel belongs to a booked shipment.

**Pickup**

9. The service groups booked shipments by warehouse and pickup date, and creates a `pickup_request` with the carrier.
10. Shipments in one pickup request are linked through `shipment_pickup_requests`.
11. When the carrier confirms a pickup scan, the shipment moves to `picked_up` and the service publishes `shipment.picked_up`. This event triggers stock ship confirmation in inventory.
12. A pickup that is not collected is marked `missed`. Shipments return to `awaiting_pickup` and are rebooked for the next run.

**Tracking**

13. Carrier events arrive by webhook or by polling. Both paths write to `shipment_events`.
14. Webhooks are verified with `carriers.webhook_secret` before processing. Unverified payloads are rejected and logged.
15. Each event is mapped from `carrier_event_code` to a normalized status. Unknown codes are stored with status `unknown` and raise a review flag.
16. Duplicate events are ignored by the unique key on `shipment_events`.
17. `shipments.status` is a cached value. It is updated in the same transaction as each event insert, and only moves forward. Events that would move status backward (for example, a late `in_transit` after `delivered`) are stored but do not change the status.
18. Polling runs on shipments in `booked`, `awaiting_pickup`, `picked_up`, `in_transit`, or `out_for_delivery` that have had no event for a configured interval.

**Exceptions**

19. `delivery_failed` is set when the carrier reports a failed attempt. The customer is notified through web. The carrier decides on redelivery or return.
20. `returned_to_sender` is set when the parcel returns to the warehouse. Inventory is notified through `shipment.returned` so staff can receive it back (out of scope for now, store the event).
21. `lost` is set when the carrier reports loss. Publish `shipment.exception` so web and support are aware.
22. `cancelled` is allowed only before pickup. Cancelling calls the carrier cancellation API. If the carrier refuses, the shipment stays active and an exception is raised.

**Cancellation from inventory**

23. `fulfillment.cancelled` (published by inventory when an order is cancelled before pickup) cancels the shipment if it is not yet picked up, and publishes `shipment.cancelled`.

### 4.3 Shipment status flow

Main path:

created → booked → awaiting_pickup → picked_up → in_transit → out_for_delivery → delivered

Side paths:

- booked or awaiting_pickup → cancelled
- in_transit or out_for_delivery → delivery_failed → (in_transit or returned_to_sender)
- any state after pickup → lost
- in_transit → returned_to_sender

Status meaning:

| Status | Meaning |
|---|---|
| created | Shipment record exists, not yet booked |
| booked | Carrier accepted, tracking number issued |
| awaiting_pickup | Included in a pickup request, waiting for the carrier |
| picked_up | Carrier scanned the parcel at the warehouse |
| in_transit | Moving between carrier facilities |
| out_for_delivery | With the local courier |
| delivered | Delivered to customer |
| delivery_failed | Attempt failed |
| returned_to_sender | Back with the sender |
| cancelled | Cancelled before pickup |
| lost | Carrier reports loss |

### 4.4 Events

| Event | Direction | Payload (summary) | Consumers |
|---|---|---|---|
| `fulfillment.ready_to_ship` | in (inventory) | fulfillment_order_id, order_id, packages, items, destination | shipment booking |
| `fulfillment.cancelled` | in (inventory) | fulfillment_order_id | cancel shipment if not picked up |
| `shipment.booked` | out | shipment_id, fulfillment_order_ref, order_id, tracking numbers | web (show tracking), inventory (status) |
| `shipment.picked_up` | out | shipment_id, fulfillment_order_ref, picked_up_at | inventory (ship confirm), web (order shipped) |
| `shipment.status_changed` | out | shipment_id, order_id, status, location_text, occurred_at | web (tracking timeline) |
| `shipment.delivered` | out | shipment_id, order_id, delivered_at | web (order delivered) |
| `shipment.exception` | out | shipment_id, order_id, status, reason | web, support |
| `shipment.cancelled` | out | shipment_id, fulfillment_order_ref | inventory (reverse packing) |

### 4.5 Input pages

Most data comes from the carrier. Staff input is limited to:

| Page | Users | Input method | Notes |
|---|---|---|---|
| `/carriers` | Admin | Form | API settings, webhook secret, active flag |
| `/carriers/:id/services` | Admin | Form | Service levels and limits |
| `/addresses` | Admin | Form | Warehouse address, plus customer addresses if not copied from web |
| `/shipments` | Staff | Read-only list, search by order or tracking | Filters by status |
| `/shipments/:id` | Staff | Read-only detail, timeline, packages | Reprint label, cancel before pickup, mark exception reviewed |
| `/pickups` | Dispatcher | Form to request pickup, read-only list | Choose date and window |
| `/review` | Staff | Form | Resolve unknown carrier codes and failed bookings |

---

## 5. Cross-service sequence

1. Customer places order in web. Web publishes `order.placed`.
2. Inventory allocates stock and publishes `inventory.allocated`. Web proceeds to payment.
3. Staff receive, putaway, pick, and pack in inventory. Packing publishes `fulfillment.ready_to_ship`.
4. Shipment books the parcels with the carrier and publishes `shipment.booked`. Web shows the tracking number to the customer.
5. Carrier collects the parcels in a pickup run. Shipment publishes `shipment.picked_up`.
6. Inventory moves stock to shipped. Web marks the order as shipped.
7. Carrier events update shipment status. Each change is published as `shipment.status_changed`, and web updates the timeline.
8. On delivery, shipment publishes `shipment.delivered`. Web marks the order delivered.

Failure paths:

- No stock: `inventory.allocation_failed`. Web informs the customer or cancels.
- Booking fails: shipment is flagged for review. Inventory keeps packed stock until resolved.
- Customer cancels before pickup: web publishes `order.cancelled`. Inventory releases stock and cancels fulfillment, which publishes `fulfillment.cancelled`. Shipment cancels and publishes `shipment.cancelled`.

---

## 6. Kafka topics

| Topic | Producer | Partition key | Consumers |
|---|---|---|---|
| `orders.placed` | web | order_id | inventory |
| `orders.cancelled` | web | order_id | inventory |
| `products.changed` | web | sku | inventory |
| `inventory.allocated` | inventory | order_id | web |
| `inventory.allocation_failed` | inventory | order_id | web |
| `fulfillment.ready_to_ship` | inventory | fulfillment_order_id | shipment |
| `fulfillment.cancelled` | inventory | fulfillment_order_id | shipment |
| `shipment.booked` | shipment | order_id | web, inventory |
| `shipment.picked_up` | shipment | fulfillment_order_ref | inventory, web |
| `shipment.status_changed` | shipment | order_id | web |
| `shipment.delivered` | shipment | order_id | web |
| `shipment.exception` | shipment | order_id | web |
| `shipment.cancelled` | shipment | fulfillment_order_ref | inventory |

Partitioning by order keeps all events for one order in order.

### Event envelope (all topics)

```json
{
  "event_id": "uuid",
  "event_type": "shipment.picked_up",
  "occurred_at": "2026-12-03T10:00:00Z",
  "producer": "shipment",
  "schema_version": 1,
  "payload": {}
}
```

Consumers store `event_id` in `inbox_events` in the same transaction as their side effects, and skip events already present.

---

## 7. Error handling and idempotency

| Situation | Handling |
|---|---|
| Duplicate Kafka message | Skipped via `inbox_events` |
| Concurrent balance change | `lock_version` conflict, retry once, then show a message to staff |
| Carrier API timeout | Retry with exponential backoff, then flag for review |
| Webhook with invalid signature | Reject with 401, log, do not process |
| Unknown carrier event code | Store raw event, set status `unknown`, flag for review |
| Event arrives before its parent exists | Store in a retry queue; process when the parent row exists, or after a timeout raise an alert |
| Outbox publish failure | Relay retries; rows stay in `outbox_events` until `published_at` is set |
| Negative stock attempt | Rejected by check constraint and by model validation |

---

## 8. Decisions still open

| # | Question | Impact |
|---|---|---|
| 1 | Does web reject orders when stock is short, or accept them as backorders? | Allocation rule 15 |
| 2 | Is the pick step a status change or a move to a packing location? | Rule 22 |
| 3 | Does the carrier generate tracking numbers, or does the app generate them and pass them to the carrier? | Booking rule 4 |
| 4 | Is one shipment per fulfillment order enough, or do you need split shipments? | Shipment table design |
| 5 | Is cash on delivery in scope later? | Would add `cod_amount_cents` and a reconciliation flow |
| 6 | Which carrier is first, and does it support webhooks or only polling? | Tracking rule 13 and polling in rule 18 |
| 7 | Which carrier service levels do you offer at checkout? | `carrier_services` seed data |
| 8 | Do you need a movement type for manual adjustments before go-live? | Section 3.1 gap |

---

## 9. Build order

1. Inventory: receiving and putaway pages, balance and movement services (already drafted).
2. Inventory: allocation consumer for `orders.placed`, and fulfillment tables.
3. Inventory: pick and pack pages, `fulfillment.ready_to_ship` publisher.
4. Shipment: migrations, carrier simulator, booking consumer, `shipment.booked` publisher.
5. Shipment: label storage, pickup requests, `shipment.picked_up`.
6. Inventory: `shipment.picked_up` consumer and ship confirmation.
7. Shipment: webhook and polling tracking, status and exception events.
8. Web: projection tables and order page tracking view.
