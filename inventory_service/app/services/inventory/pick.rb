module Inventory
  class Pick
    class Error < StandardError; end

    def initialize(allocation:, scanned_bin_code:, quantity:, user: "system")
      @allocation = allocation
      @scanned_bin_code = scanned_bin_code.to_s.strip
      @quantity = quantity.to_i
      @user = user.presence || "system"
    end

    def call
      raise Error, "Quantity must be positive" unless @quantity.positive?

      ActiveRecord::Base.transaction do
        alloc = Allocation.lock.find(@allocation.id)
        @allocation = alloc

        validate_pickable!(alloc)
        validate_bin!(alloc)

        if @quantity != alloc.quantity
          raise Error,
                "Pick the full allocated quantity (#{alloc.quantity}) in one scan"
        end

        line = FulfillmentLine.lock.find(alloc.fulfillment_line_id)

        validate_line_pick!(line, alloc)

        order = FulfillmentOrder.find(line.fulfillment_order_id)

        balance = InventoryBalance.lock.find(alloc.balance_id)

        alloc.mark_picked!

        line.update!(
          quantity_picked: line.quantity_picked + alloc.quantity
        )

        if alloc.fulfillment_order.status == "allocated"
          alloc.fulfillment_order.mark_picking!
        end

        all_picked = order.fulfillment_lines.all?(&:fully_picked?)

        if all_picked
          order.update!(status: "packed")
        end

        StockMovement.create!(
          item_id: alloc.item.id,
          from_location_id: balance.location_id,
          to_location_id: balance.location_id,
          from_status: "allocated",
          to_status: "allocated",
          quantity: alloc.quantity,
          movement_type: "pick",
          reference_type: "Allocation",
          reference_id: alloc.id.to_s,
          created_by: @user
        )

        alloc.reload
      end
    end

    private

    def validate_pickable!(alloc)
      unless alloc.status == "allocated"
        raise Error, "Allocation is #{alloc.status}, cannot pick"
      end

      if alloc.expired?
        raise Error,
              "Allocation expired at #{alloc.expires_at}, release it first"
      end
    end

    def validate_bin!(alloc)
      expected = alloc.balance.location.code

      unless @scanned_bin_code.casecmp?(expected)
        raise Error,
              "Bin mismatch: expected #{expected}, scanned #{@scanned_bin_code}"
      end
    end

    def validate_line_pick!(line, alloc)
      new_total = line.quantity_picked + alloc.quantity

      if new_total > line.quantity_allocated
        raise Error,
              "Line would be over-picked: " \
              "#{line.quantity_picked} + #{alloc.quantity} > #{line.quantity_allocated}"
      end
    end
  end
end
