class OrderCreatedConsumer < ApplicationConsumer
  def consume
    messages.each do |message|
      process_order(message.payload)
    end
  end

  private

  def process_order(data)
    ActiveRecord::Base.transaction do
      inventory = Inventory.lock.find_by(product_id: data['product_id'])
      unless inventory
        logger.warn "[inventory] product #{data['product_id']} not found, skip"
        return
      end

      if inventory.stock < data['quantity']
        logger.warn "[inventory] insufficient stock for product #{data['product_id']}"
        return
      end

      inventory.decrement!(:stock, data['quantity'])
      logger.info "[inventory] order #{data['order_id']} deducted #{data['quantity']} of product #{data['product_id']}"
    end
  end
end
