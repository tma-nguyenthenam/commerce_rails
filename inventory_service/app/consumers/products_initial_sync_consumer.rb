class ProductsInitialSyncConsumer < ApplicationConsumer
  def consume
    messages.each do |message|
      process_products_initial_sync(message.payload)
    end
  end

  private

  def process_products_initial_sync(payload)
    case payload['event_type']
      when 'product_created'
      Item.find_or_create_by!(product_id: payload['product_id']) do |i|
        i.sku = payload['data']['sku']
        i.product_id = payload['data']['product_id']
        i.name = payload['data']['name']
      end
      logger.info "[inventory] update or create product #{payload['product_id']}"
    end
  end
end
