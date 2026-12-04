I've written the base migrations for the inventory service. They cover warehouses and locations, items, balances, the movement ledger, inbound receiving, fulfillment, allocations, packing, and the Kafka outbox and inbox. Serials, lots, item packages, transfers, and stock counts are left out for now, as you asked.

## Migration files

Put these in `db/migrate/`. The filenames are ordered so they run in sequence.

### `20261203100001_create_warehouses_and_locations.rb`

```ruby
class CreateWarehousesAndLocations < ActiveRecord::Migration[7.1]
  def change
    create_table :warehouses do |t|
      t.string  :code, null: false
      t.string  :name, null: false
      t.string  :timezone, null: false, default: "Asia/Ho_Chi_Minh"
      t.boolean :active, null: false, default: true

      t.timestamps
    end
    add_index :warehouses, :code, unique: true

    create_table :locations do |t|
      t.references :warehouse, null: false, foreign_key: true
      t.references :parent, foreign_key: { to_table: :locations }
      t.string :code, null: false
      t.string :location_type, null: false
      t.string :status, null: false, default: "active"

      t.timestamps

      t.check_constraint(
        "location_type IN ('zone','aisle','bin','receiving_dock','staging','packing','quarantine','shipping_dock')",
        name: "locations_type_valid"
      )
      t.check_constraint(
        "status IN ('active','blocked')",
        name: "locations_status_valid"
      )
    end
    add_index :locations, [:warehouse_id, :code], unique: true
  end
end
```

### `20261203100002_create_items.rb`

```ruby
class CreateItems < ActiveRecord::Migration[7.1]
  def change
    create_table :items do |t|
      t.string  :sku, null: false
      t.bigint  :product_id                     # reference to web products.id
      t.string  :name, null: false              # copied from web for labels and pick lists
      t.string  :unit_of_measure, null: false, default: "each"
      t.integer :weight_g
      t.integer :length_mm
      t.integer :width_mm
      t.integer :height_mm
      t.string  :tracking_type, null: false, default: "none"   # reserved for IMEI/serial later
      t.boolean :requires_expiry, null: false, default: false
      t.string  :status, null: false, default: "active"

      t.timestamps

      t.check_constraint(
        "status IN ('active','discontinued')",
        name: "items_status_valid"
      )
      t.check_constraint(
        "tracking_type IN ('none')",
        name: "items_tracking_type_valid"
      )
    end
    add_index :items, :sku, unique: true
    add_index :items, :product_id
  end
end
```

### `20261203100003_create_inventory_balances_and_stock_movements.rb`

```ruby
class CreateInventoryBalancesAndStockMovements < ActiveRecord::Migration[7.1]
  def change
    create_table :inventory_balances do |t|
      t.references :item, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.string  :stock_status, null: false, default: "available"
      t.integer :quantity, null: false, default: 0
      t.integer :lock_version, null: false, default: 0

      t.timestamps

      t.check_constraint("quantity >= 0", name: "balances_quantity_nonnegative")
      t.check_constraint(
        "stock_status IN ('available','allocated','damaged','quarantine','in_transit')",
        name: "balances_status_valid"
      )
    end
    add_index :inventory_balances, [:item_id, :location_id, :stock_status],
              unique: true, name: "index_balances_on_item_location_status"

    create_table :stock_movements do |t|
      t.references :item, null: false, foreign_key: true
      t.references :from_location, foreign_key: { to_table: :locations }
      t.references :to_location, foreign_key: { to_table: :locations }
      t.string  :from_status
      t.string  :to_status
      t.integer :quantity, null: false
      t.string  :movement_type, null: false
      t.string  :reference_type
      t.string  :reference_id
      t.string  :created_by, null: false, default: "system"
      t.datetime :created_at, null: false, default: -> { "CURRENT_TIMESTAMP" }

      # Append-only ledger: no updated_at

      t.check_constraint("quantity > 0", name: "movements_quantity_positive")
      t.check_constraint(
        "movement_type IN ('opening_balance','receipt','putaway','allocate','deallocate','pick','pack','ship','transfer','damage','return','quarantine')",
        name: "movements_type_valid"
      )
    end
    add_index :stock_movements, [:reference_type, :reference_id]
    add_index :stock_movements, :created_at
  end
end
```

Note that there is no `adjustment` or `cycle_count` movement type. Because recounts aren't logged yet, quantity corrections update `inventory_balances` directly. Add the movement type later when you start logging adjustments.

### `20261203100004_create_inbound.rb`

```ruby
class CreateInbound < ActiveRecord::Migration[7.1]
  def change
    create_table :inbound_shipments do |t|
      t.string   :reference, null: false          # PO number from supplier
      t.string   :supplier_name, null: false
      t.references :warehouse, null: false, foreign_key: true
      t.string   :status, null: false, default: "expected"
      t.datetime :expected_at
      t.datetime :received_at
      t.text     :notes

      t.timestamps

      t.check_constraint(
        "status IN ('expected','receiving','received','closed')",
        name: "inbound_status_valid"
      )
    end
    add_index :inbound_shipments, :reference, unique: true

    create_table :inbound_lines do |t|
      t.references :inbound_shipment, null: false, foreign_key: true
      t.references :item, null: false, foreign_key: true
      t.integer :expected_quantity, null: false
      t.integer :received_quantity, null: false, default: 0
      t.integer :damaged_quantity, null: false, default: 0
      t.text    :notes

      t.timestamps

      t.check_constraint("expected_quantity > 0", name: "inbound_expected_positive")
      t.check_constraint("received_quantity >= 0", name: "inbound_received_nonnegative")
      t.check_constraint("damaged_quantity >= 0", name: "inbound_damaged_nonnegative")
    end
    add_index :inbound_lines, [:inbound_shipment_id, :item_id], unique: true
  end
end
```

### `20261203100005_create_fulfillment.rb`

```ruby
class CreateFulfillment < ActiveRecord::Migration[7.1]
  def change
    create_table :fulfillment_orders do |t|
      t.bigint  :order_id, null: false            # reference to web orders.id
      t.references :warehouse, null: false, foreign_key: true
      t.string  :status, null: false, default: "pending"
      t.uuid    :shipment_ref                     # set when shipment service books it
      t.datetime :packed_at
      t.datetime :shipped_at

      t.timestamps

      t.check_constraint(
        "status IN ('pending','allocated','picking','packed','ready_to_ship','shipped','cancelled')",
        name: "fulfillment_orders_status_valid"
      )
    end
    add_index :fulfillment_orders, [:order_id, :warehouse_id], unique: true
    add_index :fulfillment_orders, :shipment_ref

    create_table :fulfillment_lines do |t|
      t.references :fulfillment_order, null: false, foreign_key: true
      t.references :item, null: false, foreign_key: true
      t.integer :quantity_requested, null: false
      t.integer :quantity_allocated, null: false, default: 0
      t.integer :quantity_picked, null: false, default: 0
      t.integer :quantity_packed, null: false, default: 0

      t.timestamps

      t.check_constraint("quantity_requested > 0", name: "fl_requested_positive")
      t.check_constraint("quantity_allocated >= 0", name: "fl_allocated_nonnegative")
      t.check_constraint("quantity_picked >= 0", name: "fl_picked_nonnegative")
      t.check_constraint("quantity_packed >= 0", name: "fl_packed_nonnegative")
      t.check_constraint("quantity_allocated <= quantity_requested", name: "fl_allocated_lte_requested")
      t.check_constraint("quantity_picked <= quantity_allocated", name: "fl_picked_lte_allocated")
      t.check_constraint("quantity_packed <= quantity_picked", name: "fl_packed_lte_picked")
    end
    add_index :fulfillment_lines, [:fulfillment_order_id, :item_id], unique: true

    create_table :allocations do |t|
      t.references :fulfillment_line, null: false, foreign_key: true
      t.references :balance, null: false, foreign_key: { to_table: :inventory_balances }
      t.integer  :quantity, null: false
      t.string   :status, null: false, default: "allocated"
      t.datetime :expires_at                        # for unpaid holds; swept by a job

      t.timestamps

      t.check_constraint("quantity > 0", name: "allocations_quantity_positive")
      t.check_constraint(
        "status IN ('allocated','picked','packed','shipped','released')",
        name: "allocations_status_valid"
      )
    end
    add_index :allocations, :status
    add_index :allocations, :expires_at

    create_table :fulfillment_packages do |t|
      t.references :fulfillment_order, null: false, foreign_key: true
      t.integer :package_number, null: false
      t.integer :length_mm
      t.integer :width_mm
      t.integer :height_mm
      t.integer :weight_g

      t.timestamps

      t.check_constraint("package_number > 0", name: "fp_number_positive")
    end
    add_index :fulfillment_packages, [:fulfillment_order_id, :package_number],
              unique: true, name: "index_fp_on_order_and_number"

    create_table :fulfillment_package_items do |t|
      t.references :fulfillment_package, null: false, foreign_key: true
      t.references :item, null: false, foreign_key: true
      t.integer :quantity, null: false

      t.timestamps

      t.check_constraint("quantity > 0", name: "fpi_quantity_positive")
    end
    add_index :fulfillment_package_items, [:fulfillment_package_id, :item_id],
              unique: true, name: "index_fpi_on_package_and_item"
  end
end
```

### `20261203100006_create_event_tables.rb`

```ruby
class CreateEventTables < ActiveRecord::Migration[7.1]
  def change
    create_table :outbox_events, id: :uuid do |t|
      t.string   :aggregate_type, null: false
      t.string   :aggregate_id, null: false
      t.string   :event_type, null: false
      t.jsonb    :payload, null: false, default: {}
      t.datetime :published_at

      t.datetime :created_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
    end
    add_index :outbox_events, :created_at,
              where: "published_at IS NULL",
              name: "index_outbox_unpublished"

    create_table :inbox_events, id: false do |t|
      t.uuid     :event_id, null: false
      t.string   :consumer, null: false
      t.datetime :processed_at, null: false, default: -> { "CURRENT_TIMESTAMP" }
    end
    add_index :inbox_events, [:event_id, :consumer], unique: true
  end
end
```

## Running them

Make sure the Sinatra app has the Rake tasks wired up, then run:

```bash
bundle exec rake db:create
bundle exec rake db:migrate
```

Use PostgreSQL. The check constraints and the partial index on `outbox_events` depend on it.

## What's in this set

| Table | Purpose | Used in workflow step |
|---|---|---|
| `warehouses` | Physical warehouse | 0 |
| `locations` | Zones, bins, docks, packing area | 0, 6 |
| `items` | Item master, synced from web by SKU | 1 |
| `inventory_balances` | Quantity per item, location, status | 3, 5, 6, 7, 8, 13 |
| `stock_movements` | Ledger for receipts, putaway, allocate, pick, pack, ship | 3, 6, 7, 8, 9, 11 |
| `inbound_shipments` / `inbound_lines` | Supplier purchase and receiving, manual entry | 2, 3 |
| `fulfillment_orders` / `fulfillment_lines` | Pick and pack job per order per warehouse | 7, 8, 9 |
| `allocations` | Specific stock held for a line | 7, 8, 9 |
| `fulfillment_packages` / `fulfillment_package_items` | Parcels from packing | 9 |
| `outbox_events` / `inbox_events` | Kafka publish and consume | Automatic steps |

## Design decisions in these migrations

- **Single-person-per-warehouse scope.** There are no users, roles, or permissions tables. Add them when you need audit by user. `created_by` on `stock_movements` is a plain string for now.
- **`tracking_type` is constrained to `'none'`.** The column is there so you can add `imei` later without a schema change. Expand the check constraint when you add serial tracking.
- **Recounts update quantity directly** on `inventory_balances`. Use optimistic locking (`lock_version`) so two people editing the same balance don't overwrite each other.
- **`inventory_balances` is unique per item, location, and status.** Quantity changes are updates to existing rows, so a balance row is created the first time stock lands in a bin.
- **Fulfillment quantities are checked against each other** (`picked <= allocated <= requested`), so the database rejects impossible progress even if the app has a bug.
- **Cross-service IDs are plain columns** (`order_id`, `product_id`, `shipment_ref`) without foreign keys, since those rows live in other databases.

## Follow-up work

- Add the `inventory_balances` lock handling in the model with `lock_version` (ActiveRecord handles the check automatically once the column exists).
- Create ActiveRecord models with the validations that mirror the check constraints, so the Sinatra forms show errors before hitting the database.
- When you add serials, you'll need a `serial_units` migration and a change to `tracking_type` and `allocations` (adding `serial_unit_id`).

Here's the first batch of ActiveRecord models, matching the migrations and the receiving service. Each model's validations mirror the database check constraints, so the forms show errors before the database rejects a write.


## Models

Sinatra doesn't autoload, so load the models after ActiveRecord connects. Associations are resolved lazily, so the order below doesn't matter for correctness.

```ruby
# config/boot.rb (or top of app/app.rb, after the database connection is set up)
Dir[File.join(InventoryApp.root, "app", "models", "*.rb")].sort.each { |f| require f }
```

## app/models/warehouse.rb

```ruby
class Warehouse < ActiveRecord::Base
  has_many :locations, dependent: :restrict_with_error
  has_many :inbound_shipments
  has_many :fulfillment_orders

  validates :code, presence: true, uniqueness: true,
                   format: { with: /\A[A-Z0-9-]+\z/, message: "uppercase letters, digits and dashes only" }
  validates :name, presence: true
  validates :timezone, presence: true

  scope :active, -> { where(active: true) }

  def receiving_dock
    locations.find_by!(location_type: "receiving_dock")
  end
end
```

## app/models/location.rb

```ruby
class Location < ActiveRecord::Base
  LOCATION_TYPES = %w[zone aisle bin receiving_dock staging packing quarantine shipping_dock].freeze
  STATUSES       = %w[active blocked].freeze

  belongs_to :warehouse
  belongs_to :parent, class_name: "Location", optional: true
  has_many   :children, class_name: "Location", foreign_key: :parent_id, dependent: :restrict_with_error
  has_many   :inventory_balances, dependent: :restrict_with_error

  validates :code, presence: true, uniqueness: { scope: :warehouse_id }
  validates :location_type, inclusion: { in: LOCATION_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validate  :parent_in_same_warehouse

  scope :bins,   -> { where(location_type: "bin") }
  scope :active, -> { where(status: "active") }

  private

  def parent_in_same_warehouse
    return if parent.nil?
    errors.add(:parent, "must be in the same warehouse") if parent.warehouse_id != warehouse_id
  end
end
```

## app/models/item.rb

```ruby
class Item < ActiveRecord::Base
  UNITS          = %w[each box kg].freeze
  STATUSES       = %w[active discontinued].freeze
  TRACKING_TYPES = %w[none].freeze   # expand when serial tracking is added

  has_many :inventory_balances, dependent: :restrict_with_error
  has_many :stock_movements
  has_many :inbound_lines
  has_many :fulfillment_lines

  validates :sku, presence: true, uniqueness: true,
                  format: { with: /\A[A-Za-z0-9._-]+\z/ }
  validates :name, presence: true
  validates :unit_of_measure, inclusion: { in: UNITS }
  validates :tracking_type, inclusion: { in: TRACKING_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validates :weight_g, :length_mm, :width_mm, :height_mm,
            numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  scope :active, -> { where(status: "active") }

  # Called from the product.created / product.updated consumer.
  # Only SKU, name and product_id are synced; prices stay in web.
  def self.sync_from_product!(sku:, name:, product_id:)
    item = find_or_initialize_by(sku: sku)
    item.name = name
    item.product_id = product_id
    item.save!
    item
  end
end
```

## app/models/inventory_balance.rb

```ruby
class InventoryBalance < ActiveRecord::Base
  class InsufficientStock < StandardError; end

  STATUSES = %w[available allocated damaged quarantine in_transit].freeze

  # lock_version is used automatically by ActiveRecord for optimistic locking.

  belongs_to :item
  belongs_to :location
  has_many   :allocations, foreign_key: :balance_id, dependent: :restrict_with_error

  validates :stock_status, inclusion: { in: STATUSES }
  validates :quantity, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :item_id, uniqueness: { scope: %i[location_id stock_status] }

  scope :available, -> { where(stock_status: "available") }

  def increase!(amount)
    update!(quantity: quantity + amount)
  end

  def decrease!(amount)
    raise InsufficientStock, "Only #{quantity} available" if amount > quantity
    update!(quantity: quantity - amount)
  end
end
```

`increase!` and `decrease!` are the only methods that change a balance. If another request updated the row first, `update!` raises `ActiveRecord::StaleObjectError`, which the caller can retry.

## app/models/stock_movement.rb

```ruby
class StockMovement < ActiveRecord::Base
  MOVEMENT_TYPES = %w[opening_balance receipt putaway allocate deallocate pick pack
                      ship transfer damage return quarantine].freeze

  belongs_to :item
  belongs_to :from_location, class_name: "Location", optional: true
  belongs_to :to_location,   class_name: "Location", optional: true

  validates :movement_type, inclusion: { in: MOVEMENT_TYPES }
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :created_by, presence: true
  validate  :needs_a_location

  scope :for_reference, ->(type, id) { where(reference_type: type, reference_id: id.to_s) }

  # Append-only: once saved, the ledger row cannot be changed or deleted.
  def readonly?
    persisted? || super
  end

  private

  def needs_a_location
    return if from_location_id || to_location_id
    errors.add(:base, "needs a from or to location")
  end
end
```

## app/models/inbound_shipment.rb

```ruby
class InboundShipment < ActiveRecord::Base
  STATUSES = %w[expected receiving received closed].freeze

  belongs_to :warehouse
  has_many   :inbound_lines, dependent: :destroy

  accepts_nested_attributes_for :inbound_lines, allow_destroy: true

  validates :reference, presence: true, uniqueness: true
  validates :supplier_name, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :awaiting, -> { where(status: %w[expected receiving]) }

  def mark_receiving!
    update!(status: "receiving") if status == "expected"
  end
end
```

I named the scope `awaiting` rather than `open`, because `open` clashes with `Kernel#open`.

## app/models/inbound_line.rb

```ruby
class InboundLine < ActiveRecord::Base
  belongs_to :inbound_shipment
  belongs_to :item

  validates :expected_quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :received_quantity, :damaged_quantity,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :item_id, uniqueness: { scope: :inbound_shipment_id }
  validate  :not_over_receipt

  def remaining
    expected_quantity - received_quantity - damaged_quantity
  end

  private

  def not_over_receipt
    return if received_quantity + damaged_quantity <= expected_quantity
    errors.add(:base, "received quantity exceeds expected quantity")
  end
end
```

## Small updates to the earlier code

The receiving service and view can use the new methods:

```ruby
# In Inventory::ReceiveStock, replace the remaining calculation:
def validate_not_over_receipt!(line)
  if @good_quantity + @damaged_quantity > line.remaining
    raise Error, "Only #{line.remaining} units remain on this line"
  end
end

# And replace the status update with:
line.inbound_shipment.mark_receiving!
```

```erb
<%# In receiving/show.erb, replace the inline calculation: %>
<% remaining = line.remaining %>
```

In `receive_into`, `balance.quantity += qty; balance.save!` should become `balance.increase!(qty)`, so every balance change goes through the same method.

## Next

Next I'd write the fulfillment models (`FulfillmentOrder`, `FulfillmentLine`, `Allocation`, `FulfillmentPackage`, `FulfillmentPackageItem`) and the `Fulfillment::Allocate` service, since allocation is what ties orders to stock.