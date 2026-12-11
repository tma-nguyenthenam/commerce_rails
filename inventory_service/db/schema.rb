# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_04_034819) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "allocations", force: :cascade do |t|
    t.bigint "fulfillment_line_id", null: false
    t.bigint "balance_id", null: false
    t.integer "quantity", null: false
    t.string "status", default: "allocated", null: false
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["balance_id"], name: "index_allocations_on_balance_id"
    t.index ["expires_at"], name: "index_allocations_on_expires_at"
    t.index ["fulfillment_line_id"], name: "index_allocations_on_fulfillment_line_id"
    t.index ["status"], name: "index_allocations_on_status"
    t.check_constraint "quantity > 0", name: "allocations_quantity_positive"
    t.check_constraint "status::text = ANY (ARRAY['allocated'::character varying::text, 'picked'::character varying::text, 'packed'::character varying::text, 'shipped'::character varying::text, 'released'::character varying::text])", name: "allocations_status_valid"
  end

  create_table "fulfillment_lines", force: :cascade do |t|
    t.bigint "fulfillment_order_id", null: false
    t.bigint "item_id", null: false
    t.integer "quantity_requested", null: false
    t.integer "quantity_allocated", default: 0, null: false
    t.integer "quantity_picked", default: 0, null: false
    t.integer "quantity_packed", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fulfillment_order_id", "item_id"], name: "index_fulfillment_lines_on_fulfillment_order_id_and_item_id", unique: true
    t.index ["fulfillment_order_id"], name: "index_fulfillment_lines_on_fulfillment_order_id"
    t.index ["item_id"], name: "index_fulfillment_lines_on_item_id"
    t.check_constraint "quantity_allocated <= quantity_requested", name: "fl_allocated_lte_requested"
    t.check_constraint "quantity_allocated >= 0", name: "fl_allocated_nonnegative"
    t.check_constraint "quantity_packed <= quantity_picked", name: "fl_packed_lte_picked"
    t.check_constraint "quantity_packed >= 0", name: "fl_packed_nonnegative"
    t.check_constraint "quantity_picked <= quantity_allocated", name: "fl_picked_lte_allocated"
    t.check_constraint "quantity_picked >= 0", name: "fl_picked_nonnegative"
    t.check_constraint "quantity_requested > 0", name: "fl_requested_positive"
  end

  create_table "fulfillment_orders", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "warehouse_id", null: false
    t.string "status", default: "pending", null: false
    t.uuid "shipment_ref"
    t.datetime "packed_at"
    t.datetime "shipped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id", "warehouse_id"], name: "index_fulfillment_orders_on_order_id_and_warehouse_id", unique: true
    t.index ["shipment_ref"], name: "index_fulfillment_orders_on_shipment_ref"
    t.index ["warehouse_id"], name: "index_fulfillment_orders_on_warehouse_id"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying::text, 'allocated'::character varying::text, 'picking'::character varying::text, 'packed'::character varying::text, 'ready_to_ship'::character varying::text, 'shipped'::character varying::text, 'cancelled'::character varying::text])", name: "fulfillment_orders_status_valid"
  end

  create_table "fulfillment_package_items", force: :cascade do |t|
    t.bigint "fulfillment_package_id", null: false
    t.bigint "item_id", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fulfillment_package_id", "item_id"], name: "index_fpi_on_package_and_item", unique: true
    t.index ["fulfillment_package_id"], name: "index_fulfillment_package_items_on_fulfillment_package_id"
    t.index ["item_id"], name: "index_fulfillment_package_items_on_item_id"
    t.check_constraint "quantity > 0", name: "fpi_quantity_positive"
  end

  create_table "fulfillment_packages", force: :cascade do |t|
    t.bigint "fulfillment_order_id", null: false
    t.integer "package_number", null: false
    t.integer "length_mm"
    t.integer "width_mm"
    t.integer "height_mm"
    t.integer "weight_g"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fulfillment_order_id", "package_number"], name: "index_fp_on_order_and_number", unique: true
    t.index ["fulfillment_order_id"], name: "index_fulfillment_packages_on_fulfillment_order_id"
    t.check_constraint "package_number > 0", name: "fp_number_positive"
  end

  create_table "inbound_lines", force: :cascade do |t|
    t.bigint "inbound_shipment_id", null: false
    t.bigint "item_id", null: false
    t.integer "expected_quantity", null: false
    t.integer "received_quantity", default: 0, null: false
    t.integer "damaged_quantity", default: 0, null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["inbound_shipment_id", "item_id"], name: "index_inbound_lines_on_inbound_shipment_id_and_item_id", unique: true
    t.index ["inbound_shipment_id"], name: "index_inbound_lines_on_inbound_shipment_id"
    t.index ["item_id"], name: "index_inbound_lines_on_item_id"
    t.check_constraint "damaged_quantity >= 0", name: "inbound_damaged_nonnegative"
    t.check_constraint "expected_quantity > 0", name: "inbound_expected_positive"
    t.check_constraint "received_quantity >= 0", name: "inbound_received_nonnegative"
  end

  create_table "inbound_shipments", force: :cascade do |t|
    t.string "reference", null: false
    t.string "supplier_name", null: false
    t.bigint "warehouse_id", null: false
    t.string "status", default: "expected", null: false
    t.datetime "expected_at"
    t.datetime "received_at"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["reference"], name: "index_inbound_shipments_on_reference", unique: true
    t.index ["warehouse_id"], name: "index_inbound_shipments_on_warehouse_id"
    t.check_constraint "status::text = ANY (ARRAY['expected'::character varying::text, 'receiving'::character varying::text, 'received'::character varying::text, 'closed'::character varying::text])", name: "inbound_status_valid"
  end

  create_table "inbox_events", id: false, force: :cascade do |t|
    t.uuid "event_id", null: false
    t.string "consumer", null: false
    t.datetime "processed_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.index ["event_id", "consumer"], name: "index_inbox_events_on_event_id_and_consumer", unique: true
  end

  create_table "inventory_balances", force: :cascade do |t|
    t.bigint "item_id", null: false
    t.bigint "location_id", null: false
    t.string "stock_status", default: "available", null: false
    t.integer "quantity", default: 0, null: false
    t.integer "lock_version", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["item_id", "location_id", "stock_status"], name: "index_balances_on_item_location_status", unique: true
    t.index ["item_id"], name: "index_inventory_balances_on_item_id"
    t.index ["location_id"], name: "index_inventory_balances_on_location_id"
    t.check_constraint "quantity >= 0", name: "balances_quantity_nonnegative"
    t.check_constraint "stock_status::text = ANY (ARRAY['available'::character varying::text, 'allocated'::character varying::text, 'damaged'::character varying::text, 'quarantine'::character varying::text, 'in_transit'::character varying::text])", name: "balances_status_valid"
  end

  create_table "items", force: :cascade do |t|
    t.string "sku", null: false
    t.bigint "product_id"
    t.string "name", null: false
    t.string "unit_of_measure", default: "each", null: false
    t.integer "weight_g"
    t.integer "length_mm"
    t.integer "width_mm"
    t.integer "height_mm"
    t.string "tracking_type", default: "none", null: false
    t.boolean "requires_expiry", default: false, null: false
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_items_on_product_id"
    t.index ["sku"], name: "index_items_on_sku", unique: true
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying::text, 'discontinued'::character varying::text])", name: "items_status_valid"
    t.check_constraint "tracking_type::text = 'none'::text", name: "items_tracking_type_valid"
  end

  create_table "locations", force: :cascade do |t|
    t.bigint "warehouse_id", null: false
    t.bigint "parent_id"
    t.string "code", null: false
    t.string "location_type", null: false
    t.string "status", default: "active", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["parent_id"], name: "index_locations_on_parent_id"
    t.index ["warehouse_id", "code"], name: "index_locations_on_warehouse_id_and_code", unique: true
    t.index ["warehouse_id"], name: "index_locations_on_warehouse_id"
    t.check_constraint "location_type::text = ANY (ARRAY['zone'::character varying::text, 'aisle'::character varying::text, 'bin'::character varying::text, 'receiving_dock'::character varying::text, 'staging'::character varying::text, 'packing'::character varying::text, 'quarantine'::character varying::text, 'shipping_dock'::character varying::text])", name: "locations_type_valid"
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying::text, 'blocked'::character varying::text])", name: "locations_status_valid"
  end

  create_table "outbox_events", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "aggregate_type", null: false
    t.string "aggregate_id", null: false
    t.string "event_type", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "published_at"
    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.index ["created_at"], name: "index_outbox_unpublished", where: "(published_at IS NULL)"
  end

  create_table "stock_movements", force: :cascade do |t|
    t.bigint "item_id", null: false
    t.bigint "from_location_id"
    t.bigint "to_location_id"
    t.string "from_status"
    t.string "to_status"
    t.integer "quantity", null: false
    t.string "movement_type", null: false
    t.string "reference_type"
    t.string "reference_id"
    t.string "created_by", default: "system", null: false
    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.index ["created_at"], name: "index_stock_movements_on_created_at"
    t.index ["from_location_id"], name: "index_stock_movements_on_from_location_id"
    t.index ["item_id"], name: "index_stock_movements_on_item_id"
    t.index ["reference_type", "reference_id"], name: "index_stock_movements_on_reference_type_and_reference_id"
    t.index ["to_location_id"], name: "index_stock_movements_on_to_location_id"
    t.check_constraint "movement_type::text = ANY (ARRAY['opening_balance'::character varying::text, 'receipt'::character varying::text, 'putaway'::character varying::text, 'allocate'::character varying::text, 'deallocate'::character varying::text, 'pick'::character varying::text, 'pack'::character varying::text, 'ship'::character varying::text, 'transfer'::character varying::text, 'damage'::character varying::text, 'return'::character varying::text, 'quarantine'::character varying::text])", name: "movements_type_valid"
    t.check_constraint "quantity > 0", name: "movements_quantity_positive"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "username", null: false
    t.string "password"
    t.string "display_name"
    t.string "avatar"
    t.string "role", null: false
    t.boolean "is_active", default: true
    t.datetime "last_login"
    t.string "token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["username"], name: "index_users_on_username", unique: true
  end

  create_table "warehouses", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.string "timezone", default: "Asia/Ho_Chi_Minh", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_warehouses_on_code", unique: true
  end

  add_foreign_key "allocations", "fulfillment_lines"
  add_foreign_key "allocations", "inventory_balances", column: "balance_id"
  add_foreign_key "fulfillment_lines", "fulfillment_orders"
  add_foreign_key "fulfillment_lines", "items"
  add_foreign_key "fulfillment_orders", "warehouses"
  add_foreign_key "fulfillment_package_items", "fulfillment_packages"
  add_foreign_key "fulfillment_package_items", "items"
  add_foreign_key "fulfillment_packages", "fulfillment_orders"
  add_foreign_key "inbound_lines", "inbound_shipments"
  add_foreign_key "inbound_lines", "items"
  add_foreign_key "inbound_shipments", "warehouses"
  add_foreign_key "inventory_balances", "items"
  add_foreign_key "inventory_balances", "locations"
  add_foreign_key "locations", "locations", column: "parent_id"
  add_foreign_key "locations", "warehouses"
  add_foreign_key "stock_movements", "items"
  add_foreign_key "stock_movements", "locations", column: "from_location_id"
  add_foreign_key "stock_movements", "locations", column: "to_location_id"
end
