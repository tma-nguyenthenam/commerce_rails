class CreateFulfillment < ActiveRecord::Migration[8.1]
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
