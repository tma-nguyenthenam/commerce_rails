module Inventory
  class ReceiveStock
    class Error < StandardError; end

    def initialize(inbound_line_id:, good_quantity:, damaged_quantity: 0,
                   receiving_dock_id:, created_by:)
      @inbound_line_id   = inbound_line_id
      @good_quantity     = Integer(good_quantity)
      @damaged_quantity  = Integer(damaged_quantity)
      @receiving_dock_id = receiving_dock_id
      @created_by        = created_by
    end

    def call
      validate_quantities!

      ActiveRecord::Base.transaction do
        line = InboundLine.lock.find(@inbound_line_id)
        validate_not_over_receipt!(line)

        receive_into(line, status: "available", qty: @good_quantity) if @good_quantity.positive?
        receive_into(line, status: "damaged",   qty: @damaged_quantity) if @damaged_quantity.positive?

        line.received_quantity += @good_quantity
        line.damaged_quantity  += @damaged_quantity
        line.save!

        line.inbound_shipment.update!(status: "receiving") if line.inbound_shipment.status == "expected"
        line
      end
    end

    private

    def validate_quantities!
      raise Error, "Quantities cannot be negative" if @good_quantity.negative? || @damaged_quantity.negative?
      raise Error, "Enter at least one quantity" if @good_quantity.zero? && @damaged_quantity.zero?
    end

    def validate_not_over_receipt!(line)
      if @good_quantity + @damaged_quantity > line.remaining
        raise Error, "Only #{line.remaining} units remain on this line"
      end
    end

    def receive_into(line, status:, qty:)
      balance = InventoryBalance.find_or_create_by!(
        item_id: line.item_id,
        location_id: @receiving_dock_id,
        stock_status: status
      )
      balance.lock!
      balance.quantity += qty
      balance.save!

      StockMovement.create!(
        item_id: line.item_id,
        to_location_id: @receiving_dock_id,
        to_status: status,
        quantity: qty,
        movement_type: "receipt",
        reference_type: "inbound_line",
        reference_id: line.id.to_s,
        created_by: @created_by
      )
    end
  end
end
