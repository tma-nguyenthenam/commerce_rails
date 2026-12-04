class ProductsInitialSyncConsumer < ApplicationConsumer
  def consume
    messages.each do |message|
      process_products_initial_sync(message.payload)
    end
  end

  private

  def process_products_initial_sync(data)
    case payload['event_type']
      when 'product_created'
      Item.create_or_update!(payload['data'])
      logger.info "[inventory] update or create product #{data['product_id']}"
    end

    # Mark batch as processed
    mark_as_consumed!
  end

  # Configure batch size
  config.batch_consuming = true
  config.batch_size = 100
end
