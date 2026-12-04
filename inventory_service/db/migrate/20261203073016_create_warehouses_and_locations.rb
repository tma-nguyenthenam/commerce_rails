class CreateWarehousesAndLocations < ActiveRecord::Migration[8.1]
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
