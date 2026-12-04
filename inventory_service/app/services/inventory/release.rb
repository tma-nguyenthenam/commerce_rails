module Inventory
  class Release
    class Error < StandardError; end

    # Releases all live allocations on an order and cancels it.
    #
    #   Inventory::Release.new(order: order, user: "supervisor").call
    #
    # Also callable per allocation for the expire-holds job:
    #
    #   Inventory::Release.new(allocation: alloc, reason: "expired").call
    #
    # Rules (spec §3.2):
    #   19. Expired allocations are released; order cancelled if nothing remains.
    #   20. Cancelling a web order before pick releases all its allocations.
    def initialize(order: nil, allocation: nil, reason: "cancelled", user: "system")
      @order = order
      @allocation = allocation
      @reason = reason
      @user = user.presence || "system"
    end

    def call
      if @allocation
        release_one!(@allocation)
      elsif @order
        release_all!(@order)
      else
        raise Error, "order or allocation required"
      end
    end

    private

    def release_all!(order)
      unless order.cancellable?
        raise Error, "Order is #{order.status}, cannot cancel"
      end

      ActiveRecord::Base.transaction do
        locked = FulfillmentOrder.lock.find(order.id)
        @order = locked

        live = locked.allocations.where(status: Allocation::LIVE_STATUSES).to_a

        # Lock balances in id order so concurrent releases cannot deadlock.
        balance_ids = live.map(&:balance_id).uniq.sort
        balances = InventoryBalance.where(id: balance_ids).lock.index_by(&:id)

        live.each do |alloc|
          release_alloc!(alloc, balances.fetch(alloc.balance_id))
        end

        locked.fulfillment_lines.each { |l| l.unpack_all! }
        locked.mark_cancelled!
        locked
      end
    end

    def release_one!(alloc)
      ActiveRecord::Base.transaction do
        locked = Allocation.lock.find(alloc.id)
        unless Allocation::LIVE_STATUSES.include?(locked.status)
          # Already released/shipped — idempotent no-op.
          return locked
        end

        balance = InventoryBalance.lock.find(locked.balance_id)
        release_alloc!(locked, balance)

        order = locked.fulfillment_order
        if order.allocations.where(status: Allocation::LIVE_STATUSES).none?
          order.mark_cancelled! if order.cancellable?
        end
        locked
      end
    end

    # Moves the allocation's stock back to available and writes a deallocate
    # movement. Does not touch the order state; callers decide.
    def release_alloc!(alloc, balance)
      qty = alloc.quantity

      # The balance row still carries `stock_status = "allocated"` for the
      # quantity this allocation holds. Return it to available.
      allocated_balance = balance
      if allocated_balance.quantity < qty
        raise Error,
          "Balance #{balance.id} has #{allocated_balance.quantity}, " \
          "cannot release #{qty}"
      end

      allocated_balance.decrease!(qty)

      available = InventoryBalance.find_or_create_by!(
        item_id: alloc.item.id,
        location_id: balance.location_id,
        stock_status: "available"
      ) { |b| b.quantity = 0 }
      available.increase!(qty)

      alloc.mark_released!

      StockMovement.create!(
        item_id: alloc.item.id,
        from_location_id: balance.location_id,
        to_location_id: balance.location_id,
        from_status: "allocated",
        to_status: "available",
        quantity: qty,
        movement_type: "deallocate",
        reference_type: "Allocation",
        reference_id: alloc.id.to_s,
        created_by: @user
      )
    end
  end
end