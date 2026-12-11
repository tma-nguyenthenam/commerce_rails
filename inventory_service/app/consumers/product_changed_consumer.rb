
class ProductChangedConsumer < ApplicationConsumer
  CONSUMER_NAME = "inventory_product_sync"

  def consume
    messages.each do |message|
      payload = parse_payload(message.payload)
      process_product(payload)
    end
  end

  private

  def parse_payload(raw)
    raw.is_a?(String) ? JSON.parse(raw) : raw
  end

  def process_product(payload)
    event_id = payload.fetch("event_id")
    event_type = payload.fetch("event_type")
    data = payload.fetch("data")

    unless %w[product.created product.updated].include?(event_type)
      logger.warn "[inventory] unsupported event: #{event_type}"
      return
    end

    ActiveRecord::Base.transaction do
      InboxEvent.create!(
        event_id: event_id,
        consumer: CONSUMER_NAME
      )

      Item.sync_from_product!(
        sku: data.fetch("sku"),
        name: data.fetch("name"),
        product_id: data.fetch("product_id")
      )
    end

    logger.info "[inventory] processed #{event_type}, SKU=#{data['sku']}"

  rescue ActiveRecord::RecordNotUnique
    logger.info "[inventory] duplicate event ignored: #{event_id}"
  end
end
