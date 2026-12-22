class CreateChatEngineMessages < ActiveRecord::Migration[8.0]
  def change
    create_table :chat_engine_messages do |t|
      t.references :conversation, null: false, foreign_key: { to_table: :chat_engine_conversations }
      t.references :sender, null: true, foreign_key: { to_table: :users }
      t.string :sender_role, null: false # "customer" or "seller"
      t.string :message_type, null: false, default: "text" # "text", "image", "sticker"
      t.text :body

      t.timestamps
    end

    add_index :chat_engine_messages, [:conversation_id, :created_at]
  end
end
