module Inventory
  class Allocate
    class Error < StandardError; end

    def initialize(fulfillment_order:, user: "system")
      @fulfillment_order = fulfillment_order
      @user = user
    end

    def logger
      AppLogger.logger
    end

    def call
      ActiveRecord::Base.transaction do
        order = FulfillmentOrder.lock.find(@fulfillment_order.id)

        order.fulfillment_lines.find_each do |line|
          allocate_line!(line)
        end

        finalize_order!(order)

        order.reload
      end
    end

    private

    def allocate_line!(line)
      logger.info "[inventory] allocate line: #{line.inspect}"
      remaining = line.remaining_to_allocate

      return if remaining <= 0

      candidate_balances(line.item_id).each do |balance|
        break if remaining.zero?

        available_qty = balance.quantity
        next if available_qty.zero?

        allocate_qty = [remaining, available_qty].min

        logger.info "[inventory] allocate line #{line.id} - balance quantity#{balance.quantity} - allocate qty: #{allocate_qty}"

        create_allocation!(line, balance, allocate_qty)

        remaining -= allocate_qty
      end
    end

    def candidate_balances(item_id)
      InventoryBalance
        .lock
        .joins(:location)
        .where(
          item_id: item_id,
          stock_status: "available"
        )
        .where(locations: { location_type: "bin" })
        .order(:created_at, "locations.code")
    end

    def create_allocation!(line, available_balance, quantity)
      allocated_balance =
        InventoryBalance.lock.find_or_create_by!(
          item_id: available_balance.item_id,
          location_id: available_balance.location_id,
          stock_status: "allocated"
        ) do |b|
          b.quantity = 0
        end

      available_balance.decrease!(quantity)
      allocated_balance.increase!(quantity)

      Allocation.create!(
        fulfillment_line: line,
        balance: allocated_balance,
        quantity: quantity,
        status: "allocated"
      )

      logger.info "[inventory] create allocation #{line.id}"

      line.record_allocation!(quantity)

      StockMovement.create!(
        item_id: available_balance.item_id,
        from_location_id: available_balance.location_id,
        to_location_id: available_balance.location_id,
        from_status: "available",
        to_status: "allocated",
        quantity: quantity,
        movement_type: "allocate",
        reference_type: "FulfillmentLine",
        reference_id: line.id.to_s,
        created_by: @user
      )
    end

    def finalize_order!(order)
      logger.info "[inventory] update status of allocation #{order.id}"
      if order.fulfillment_lines.all?(&:fully_allocated?)
        order.update!(status: "allocated")
      else
        # shortage / backorder situation
        order.update!(status: "pending")
      end
    end
  end
end