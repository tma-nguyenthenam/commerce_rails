class CreateInventoryBalancesAndStockMovements < ActiveRecord::Migration[8.1]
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
