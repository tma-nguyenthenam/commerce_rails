require 'securerandom'

module Inventory
  class Pack
    class Error < StandardError; end

    # Adds a package, or finalizes packing.
    #
    #   # Add a package
    #   Inventory::Pack.new(
    #     order: order,
    #     package_number: 1,
    #     length_mm: 200, width_mm: 150, height_mm: 100, weight_g: 800,
    #     items: [{ item_id: 1, quantity: 2 }, { item_id: 2, quantity: 1 }],
    #     user: "alice"
    #   ).call
    #
    #   # Finalize
    #   Inventory::Pack.new(order: order, finalize: true).call
    #
    # Returns the FulfillmentPackage (add mode) or the FulfillmentOrder
    # (finalize mode).
    #
    # Rules (spec §3.2):
    #   25. Packing allowed only when every line is picked = allocated = requested,
    #       or the order is explicitly split (not in scope).
    #   26. Packer creates packages, enters dimensions and weight, assigns
    #       quantities. Package item totals must equal picked quantities.
    #   27. Packing writes a `pack` movement and sets quantity_packed.
    #   28. When packing is complete, the order moves to `packed`.
    def initialize(order:, package_number: nil, length_mm: nil, width_mm: nil,
                   height_mm: nil, weight_g: nil, items: [], user: "system",
                   finalize: false)
      @order = order
      @package_number = package_number
      @length_mm = length_mm
      @width_mm = width_mm
      @height_mm = height_mm
      @weight_g = weight_g
      @items = Array(items)
      @user = user.presence || "system"
      @finalize = finalize
    end

    def call
      @finalize ? finalize! : add_package!
    end

    private

    # --- Phase 1: add a package -------------------------------------------

    def add_package!
      validate_items_present!

      ActiveRecord::Base.transaction do
        order = FulfillmentOrder.lock.find(@order.id)
        @order = order

        validate_order_packable!
        validate_dimensions!
        validate_item_quantities!

        package = FulfillmentPackage.create!(
          fulfillment_order: order,
          package_number: @package_number,
          length_mm: @length_mm,
          width_mm: @width_mm,
          height_mm: @height_mm,
          weight_g: @weight_g
        )

        @items.each do |entry|
          line = order.fulfillment_lines.find_by!(item_id: entry[:item_id])
          qty = entry[:quantity].to_i
          next if qty.zero?

          # The balance lock is not needed for the line-level guard: only
          # this order's lines move during packing, and the order row lock
          # serializes two packers on the same order.
          line.record_pack!(qty)

          FulfillmentPackageItem.create!(
            fulfillment_package: package,
            item_id: line.item_id,
            quantity: qty
          )

          allocation = line.allocations
                 .where(status: "picked")
                 .first
          location_id = allocation.balance.location_id

          StockMovement.create!(
            item_id: line.item_id,
            from_location_id: location_id,
            to_location_id: location_id,
            from_status: "allocated",
            to_status: "allocated",
            quantity: qty,
            movement_type: "pack",
            reference_type: "FulfillmentPackage",
            reference_id: package.id.to_s,
            created_by: @user
          )
        end

        package
      end
    end

    # --- Phase 2: finalize ------------------------------------------------

    def finalize!
      ActiveRecord::Base.transaction do
        order = FulfillmentOrder.lock.find(@order.id)
        @order = order

        validate_order_packable!
        validate_complete_packing!

        order.mark_packed!
        # order.mark_ready_to_ship!(shipment_ref: SecureRandom.uuid ) unless order.fully_packed?

        # The route publishes fulfillment.ready_to_ship after this returns.
        order
      end
    end

    # --- Validation -------------------------------------------------------

    def validate_order_packable!
      unless %w[picking packed].include?(@order.status)
        raise Error, "Order is #{@order.status}, cannot pack"
      end
      unless @order.fully_picked?
        raise Error, "Order is not fully picked"
      end
    end

    def validate_items_present!
      raise Error, "At least one item is required" if @items.empty?
    end

    def validate_dimensions!
      if [@length_mm, @width_mm, @height_mm, @weight_g].any?(&:nil?)
        raise Error, "Dimensions and weight are required"
      end
    end

    # Rule 26: package item totals must equal picked quantities. Two checks:
    #   - each item quantity must not exceed the line's remaining to pack
    #   - the sum across packages for each line must reach quantity_picked by
    #     the time the order is finalized (enforced in validate_complete_packing!).
    def validate_item_quantities!
      by_item = @items.group_by { |e| e[:item_id].to_i }

      by_item.each do |item_id, entries|
        line = @order.fulfillment_lines.find_by(item_id: item_id)
        raise Error, "Item #{item_id} is not on this order" unless line

        requested = entries.sum { |e| e[:quantity].to_i }
        if requested > line.remaining_to_pack
          raise Error,
            "Item #{line.item.sku}: cannot pack #{requested}, " \
            "only #{line.remaining_to_pack} remain to pack"
        end
      end
    end

    # Rule 26: package item totals must equal picked quantities.
    def validate_complete_packing!
      @order.fulfillment_lines.each do |line|
        if line.quantity_packed != line.quantity_picked
          raise Error,
            "Item #{line.item.sku}: packed #{line.quantity_packed} " \
            "of #{line.quantity_picked} picked"
        end
      end
    end
  end
end