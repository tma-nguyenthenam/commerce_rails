require 'securerandom'
require_relative '../services/inventory/allocate'

class OrderPlacedConsumer < ApplicationConsumer
  def consume
    messages.each do |message|
      create_open_fulfillment(message.payload)
      mark_as_consumed(message)
    end
  end

  private

  def create_open_fulfillment(payload)
    puts "============================================>"
    puts payload
    update_event(payload)

    order = payload['order']

    @warehouse = Warehouse.find_by(active: true) || Warehouse.first
    raise 'No warehouse available' unless @warehouse

    ActiveRecord::Base.transaction do
      fulfillment_order = FulfillmentOrder.find_or_create_by!(
        order_id: order['id']
      ) do |fo|
        fo.warehouse_id = @warehouse.id
        fo.status = 'pending'
      end

      payload['order_items']&.each do |line|
        item = Item.find_or_create_by!(
          product_id: line['product_id']
        )

        FulfillmentLine.find_or_create_by!(
          fulfillment_order_id: fulfillment_order.id,
          item_id: item.id
        ) do |fulfillment_line|
          fulfillment_line.quantity_requested = line['quantity']
        end
      end

      Inventory::Allocate.new(
        fulfillment_order: fulfillment_order
      ).call
    end
  end

  def update_event(payload)
    @inbox_event = InboxEvent.new(
      :event_id => SecureRandom.uuid,
      :consumer => "OrderPlacedConsumer " + payload['order_items'].to_json,
      :processed_at => Time.now
    )

    @inbox_event.save
  end
end
