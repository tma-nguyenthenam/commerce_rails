# require "json"
# require "active_record"

# require_relative '../app/models/base'
# require_relative '../app/models/product'

class InventoryApp
  get "/inventory/:product_id" do
    status 200
    content_type :json
    inventory = Inventory.find_by(product_id: params[:product_id])
    halt 404, { error: 'not found' }.to_json unless inventory
    inventory.to_json
  end
end

