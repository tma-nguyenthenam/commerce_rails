class CreateItems < ActiveRecord::Migration[8.1]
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
