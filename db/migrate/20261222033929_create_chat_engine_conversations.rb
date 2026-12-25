class CreateChatEngineConversations < ActiveRecord::Migration[8.0]
  def change
    create_table :chat_engine_conversations do |t|
      t.string :customer_name, null: false
      t.string :customer_email
      t.references :seller, null: true, foreign_key: { to_table: :users }
      t.string :status, null: false, default: "open"
      t.datetime :last_message_at

      t.timestamps
    end

    add_index :chat_engine_conversations, [:status, :last_message_at]
  end
end
