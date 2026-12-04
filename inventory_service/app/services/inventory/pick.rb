module Inventory
  class Pick
    class Error < StandardError; end

    # Marks one allocation as picked after verifying the scanned bin.
    #
    #   Inventory::Pick.new(
    #     allocation: alloc,
    #     scanned_bin_code: "B-01",
    #     quantity: 4,
    #     user: "alice"
    #   ).call
    #
    # Returns the allocation (reloaded).
    #
    # Rules (spec §3.2):
    #   21. Pick list is generated from the order's allocations, grouped by bin.
    #   22. Picking moves the allocation from `allocated` to `picked` (choice)
    #       and writes a `pick` movement.
    #   23. Picked quantity cannot exceed allocated quantity.
    #   24. Picking must scan the bin first; a mismatch is rejected.
    def initialize(allocation:, scanned_bin_code:, quantity:, user: "system")
      @allocation = allocation
      @scanned_bin_code = scanned_bin_code.to_s.strip
      @quantity = quantity.to_i
      @user = user.presence || "system"
    end

    def call
      raise Error, "Quantity must be positive" unless @quantity.positive?

      ActiveRecord::Base.transaction do
        # Lock the allocation first — it owns the "picked <= allocated" invariant.
        alloc = Allocation.lock.find(@allocation.id)
        @allocation = alloc

        validate_pickable!(alloc)
        validate_bin!(alloc)

        if @quantity > alloc.quantity
          raise Error, "Cannot pick #{@quantity}, only #{alloc.quantity} allocated"
        end

        # The whole allocation is picked at once in the current flow.
        # If you add partial picks, add a `quantity_picked` column to
        # allocations and decrement it here.
        if @quantity != alloc.quantity
          raise Error, "Pick the full allocated quantity (#{alloc.quantity}) in one scan"
        end

        balance = InventoryBalance.lock.find(alloc.balance_id)

        # Balance invariant: available -> allocated was done at allocation time.
        # At pick time we only move allocated -> (allocated, still on the bin,
        # but no longer allocatable because the allocation is no longer live).
        # The spec's pick step does not move stock between locations; it only
        # advances the allocation state. Rule 22 "or a status change to picked".
        #
        # If you later choose the "move to packing location" variant, replace
        # the two lines below with a decrease! on the bin balance and an
        # increase! on the packing location balance.
        alloc.mark_picked!
        alloc.fulfillment_line.record_pick!(alloc.quantity)
        alloc.fulfillment_order.mark_picking! if alloc.fulfillment_order.status == "allocated"

        StockMovement.create!(
          item_id: alloc.item.id,
          from_location_id: balance.location_id,
          to_location_id: balance.location_id,   # status change only
          from_status: "allocated",
          to_status: "allocated",
          quantity: alloc.quantity,
          movement_type: "pick",
          reference_type: "Allocation",
          reference_id: alloc.id.to_s,
          created_by: @user
        )

        alloc
      end
    end

    private

    def validate_pickable!(alloc)
      unless alloc.status == "allocated"
        raise Error, "Allocation is #{alloc.status}, cannot pick"
      end
      if alloc.expired?
        raise Error, "Allocation expired at #{alloc.expires_at}, release it first"
      end
    end

    # Rule 24: scan must match the bin the allocation lives in.
    def validate_bin!(alloc)
      expected = alloc.balance.location.code
      if @scanned_bin_code.casecmp?(expected) == false
        raise Error, "Bin mismatch: expected #{expected}, scanned #{@scanned_bin_code}"
      end
    end
  end
end