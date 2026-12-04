class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false
      t.string :username, null: false
      t.string :password
      t.string :display_name
      t.string :avatar
      t.string :role, null: false
      t.boolean :is_active, default: true
      t.datetime :last_login
      t.string :token
      t.timestamps
    end
    add_index :users, :email, unique: true
    add_index :users, :username, unique: true
  end
end
