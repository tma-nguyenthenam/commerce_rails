require "json"
require "active_record"

require_relative '../models/base'
require_relative '../models/product'

module InventoryApp
  module Routes
    def self.registered(app)
      app.get "/inventory/:product_id" do
        status 200
        product = Product.find(params[:product_id])
        halt 404, { error: "not found" }.to_json unless product
        { product_id: product[:id], stock: product[:stock] }.to_json
      end
    end
  end
end
