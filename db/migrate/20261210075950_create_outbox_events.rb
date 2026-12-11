class CreateOutboxEvents < ActiveRecord::Migration[8.0]
  def change
    create_table :outbox_events do |t|
      t.uuid :event_id, null: false

      t.string :aggregate_type, null: false
      t.string :aggregate_id, null: false

      t.string :event_type, null: false
      t.jsonb :payload, null: false, default: {}

      t.datetime :published_at
      t.integer :attempts, null: false, default: 0
      t.text :last_error

      t.timestamps
    end

    add_index :outbox_events, :event_id, unique: true
    add_index :outbox_events, :published_at
    add_index :outbox_events,
              [:aggregate_type, :aggregate_id],
              name: "index_outbox_events_on_aggregate"
  end
end
