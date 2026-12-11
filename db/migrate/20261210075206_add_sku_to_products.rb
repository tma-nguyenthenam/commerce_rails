class AddSkuToProducts < ActiveRecord::Migration[8.0]
  def up
    add_column :products, :sku, :string
    add_index :products, :sku, unique: true

    sku_mapping = {
      1 => "AO-THUN",
      2 => "QUAN-JEAN",
      3 => "GIAY-CHAY-BO",
      4 => "MU-LUOI-TRAI"
    }

    sku_mapping.each do |id, sku|
      execute <<~SQL
        UPDATE products
        SET sku = '#{sku}'
        WHERE id = #{id}
      SQL
    end
  end

  def down
    remove_index :products, :sku
    remove_column :products, :sku
  end
end