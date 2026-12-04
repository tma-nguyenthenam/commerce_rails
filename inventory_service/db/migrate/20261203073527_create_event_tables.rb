class CreateEventTables < ActiveRecord::Migration[8.1]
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
