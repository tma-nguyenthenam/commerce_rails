class AddLayoutToLocations < ActiveRecord::Migration[8.1]
  def change
    add_column :locations, :x, :float
    add_column :locations, :z, :float
    add_column :locations, :w, :float
    add_column :locations, :d, :float
    add_column :locations, :rack, :string
    add_column :locations, :level, :integer
    add_column :locations, :label, :string
  end
end
