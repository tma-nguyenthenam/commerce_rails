class CreateProcessedNotifications < ActiveRecord::Migration[8.0]
  def change
    create_table :processed_notifications do |t|
      t.string :idempotency_key, null: false
      t.bigint :order_id, null: false
      t.string :status, null: false, default: "pending"

      t.timestamps
    end

    add_index :processed_notifications,
              :idempotency_key,
              unique: true

    add_index :processed_notifications, :order_id
  end
end
