class OrderCreatedConsumer < ApplicationConsumer
  class OutOfStock < StandardError; end
  def consume
    messages.each do |message|
      process_order(message.payload)
    end
  end

  private

  def process_order(data)
    ActiveRecord::Base.transaction do
      product = Product.lock.find(data['product_id'])
      unless product
        logger.warn "[inventory] product #{data['product_id']} not found, skip"
        return
      end

      if product.stock < data['quantity']
        logger.warn "[inventory] insufficient stock for product #{data['product_id']}"
        return
      end

      updated = Product.where(id: data['product_id'])
                       .where("stock >= ?", data['quantity'])
                       .update_all(["stock = stock - ?, updated_at = ?", data['quantity'], Time.current])
      raise OutOfStock if updated.zero?
      logger.info "[inventory] order #{data['order_id']} deducted #{data['quantity']} of product #{data['product_id']}"
    end
  end
end
