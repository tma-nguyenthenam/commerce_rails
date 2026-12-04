module Inventory
  class ReceiveStock
    class Error < StandardError; end

    # Receives good and/or damaged units against one inbound line.
    #
    #   Inventory::ReceiveStock.new(
    #     line: inbound_line,
    #     good_quantity: 8,
    #     damaged_quantity: 1,
    #     user: "alice"
    #   ).call
    #
    # Returns the inbound line (reloaded).
    #
    # Rules (spec §3.2):
    #   5. Cannot receive more than expected (checked under row lock).
    #   6. Good -> available at dock; damaged -> damaged at dock.
    #   7. First receipt on an `expected` shipment moves it to `receiving`.
    def initialize(line:, good_quantity:, damaged_quantity: 0, user: "system")
      @line = line
      @good = good_quantity.to_i
      @damaged = damaged_quantity.to_i
      @user = user.presence || "system"
    end

    def call
      validate_quantities!
      validate_shipment_open!

      ActiveRecord::Base.transaction do
        # Row lock the line so two receivers cannot both pass the
        # over-receipt check on the same remaining quantity.
        line = InboundLine.lock.find(@line.id)
        @line = line

        validate_not_over_receipt!

        dock = receiving_dock!

        if @good.positive?
          receive_into!(dock, "available", @good)
        end
        if @damaged.positive?
          receive_into!(dock, "damaged", @damaged)
        end

        # Update the line counters in one write.
        line.received_quantity += @good
        line.damaged_quantity += @damaged
        line.save!

        # Advance the shipment on first receipt.
        shipment = line.inbound_shipment
        shipment.mark_receiving! if shipment.status == "expected"
      end

      @line.reload
    end

    private

    def validate_quantities!
      if @good.negative? || @damaged.negative?
        raise Error, "Quantities cannot be negative"
      end
      if @good.zero? && @damaged.zero?
        raise Error, "Enter a good or damaged quantity"
      end
    end

    def validate_shipment_open!
      status = @line.inbound_shipment.status
      unless %w[expected receiving].include?(status)
        raise Error, "Cannot receive against a #{status} shipment"
      end
    end

    # Rule 5: received + damaged must not exceed expected.
    def validate_not_over_receipt!
      remaining = @line.expected_quantity - @line.received_quantity - @line.damaged_quantity
      if @good + @damaged > remaining
        raise Error, "Only #{remaining} unit(s) remain on this line"
      end
    end

    # Rule 6: goods land at the warehouse's receiving dock.
    def receiving_dock!
      loc = @line.inbound_shipment.warehouse.locations
        .where(location_type: "receiving_dock", status: "active")
        .order(:code)
        .first
      raise Error, "No active receiving dock in this warehouse" unless loc
      loc
    end

    # Creates or updates the balance row for (item, dock, status) and writes
    # a receipt movement for the quantity. Balance changes go through
    # InventoryBalance#increase! so optimistic locking is enforced.
    def receive_into!(location, stock_status, qty)
      balance = InventoryBalance.find_or_create_by!(
        item_id: @line.item_id,
        location_id: location.id,
        stock_status: stock_status
      ) { |b| b.quantity = 0 }

      balance.increase!(qty)

      StockMovement.create!(
        item_id: @line.item_id,
        from_location_id: nil,
        to_location_id: location.id,
        from_status: nil,
        to_status: stock_status,
        quantity: qty,
        movement_type: "receipt",
        reference_type: "InboundShipment",
        reference_id: @line.inbound_shipment_id.to_s,
        created_by: @user
      )
    end
  end
end