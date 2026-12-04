class CreateInbound < ActiveRecord::Migration[8.1]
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
