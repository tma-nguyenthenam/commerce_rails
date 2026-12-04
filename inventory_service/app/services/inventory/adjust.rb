module Inventory
  class Adjust
    class Error < StandardError; end

    # Corrects a balance quantity by a signed delta.
    #
    #   Inventory::Adjust.new(
    #     item_id: 1,
    #     location_id: 7,
    #     stock_status: "available",
    #     delta: -2,
    #     reason: "damaged in bin, discarded",
    #     user: "alice"
    #   ).call
    #
    # Rules (spec §3.2):
    #   32. Staff correct a balance with a reason code. Same locking rules.
    #   33. Until adjustment logging lands, reason and user go to the app log.
    #
    # Note: no `adjustment` movement type exists yet (spec §3.1 known gap),
    # so this does NOT write a StockMovement row. Add one here when the
    # movement type is introduced.
    def initialize(item_id:, location_id:, stock_status:, delta:, reason:, user: "system")
      @item_id = item_id
      @location_id = location_id
      @stock_status = stock_status.to_s
      @delta = delta.to_i
      @reason = reason.to_s.strip
      @user = user.presence || "system"
    end

    def call
      validate_inputs!

      ActiveRecord::Base.transaction do
        balance = InventoryBalance.lock.find_by(
          item_id: @item_id,
          location_id: @location_id,
          stock_status: @stock_status
        )

        if balance.nil?
          # No balance row and a negative delta is meaningless.
          raise Error, "No balance exists for this item, location and status" if @delta.negative?
          balance = InventoryBalance.create!(
            item_id: @item_id,
            location_id: @location_id,
            stock_status: @stock_status,
            quantity: 0
          )
        end

        new_quantity = balance.quantity + @delta
        if new_quantity.negative?
          raise Error, "Adjustment would make quantity negative (current #{balance.quantity})"
        end

        # No movement type exists for adjustments yet. Log the reason and user
        # (spec rule 33) and update the balance directly.
        log_adjustment(balance, new_quantity)

        balance.update!(quantity: new_quantity)
        balance
      end
    end

    private

    def validate_inputs!
      raise Error, "Reason is required" if @reason.empty?
      raise Error, "Delta must be non-zero" if @delta.zero?
      unless InventoryBalance::STATUSES.include?(@stock_status)
        raise Error, "Unknown stock status #{@stock_status}"
      end
      Item.find(@item_id)
      Location.find(@location_id)
    end

    def log_adjustment(balance, new_quantity)
      # Until the adjustment movement type lands, this is the only audit trail.
      # Swap this for a StockMovement.create!(movement_type: "adjustment", ...)
      # once the movement type is added.
      Rails.logger.info(
        "[inventory.adjust] user=#{@user} balance_id=#{balance.id} " \
        "item=#{balance.item.sku} location=#{balance.location.code} " \
        "status=#{balance.stock_status} delta=#{@delta} " \
        "before=#{balance.quantity} after=#{new_quantity} reason=#{@reason}"
      ) if defined?(Rails) && Rails.respond_to?(:logger)
    end
  end
end