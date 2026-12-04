module Inventory
  class Putaway
    class Error < StandardError; end

    # Moves stock from one balance to a location.
    #
    #   Inventory::Putaway.new(
    #     balance_id: 42,          # the source balance (dock, available or damaged)
    #     to_location_id: 7,       # the target bin or quarantine
    #     quantity: 5,
    #     user: "alice"
    #   ).call
    #
    # Returns the StockMovement row that was written.
    #
    # Rules (spec §3.2):
    #   9. Moves stock from the receiving dock to a bin in one step per scan.
    #      Both available and damaged stock can be moved. Damaged stock goes to
    #      a quarantine location, not a bin.
    #  10. Writes a `putaway` movement with both from and to locations.
    #  11. Putaway to a blocked location is rejected.
    def initialize(balance_id:, to_location_id:, quantity:, user: "system")
      @balance_id = balance_id
      @to_location_id = to_location_id
      @quantity = quantity.to_i
      @user = user.presence || "system"
    end

    def call
      raise Error, "Quantity must be positive" unless @quantity.positive?

      ActiveRecord::Base.transaction do
        # Lock the source balance first. This is the invariant owner for the
        # "quantity never goes negative" rule. Order by id is implicit since
        # we lock exactly one row.
        source = InventoryBalance.lock.find(@balance_id)
        @source = source

        validate_source!(source)
        validate_destination!(source)

        if @quantity > source.quantity
          raise Error, "Only #{source.quantity} available at #{source.location.code}"
        end

        destination = destination_balance!(source)

        # Move the quantity. Both changes go through the model helpers so
        # optimistic locking is honored.
        source.decrease!(@quantity)
        destination.increase!(@quantity)

        movement = StockMovement.create!(
          item_id: source.item_id,
          from_location_id: source.location_id,
          to_location_id: destination.location_id,
          from_status: source.stock_status,
          to_status: destination.stock_status,
          quantity: @quantity,
          movement_type: "putaway",
          reference_type: "InventoryBalance",
          reference_id: source.id.to_s,
          created_by: @user
        )

        movement
      end
    end

    private

    def validate_source!(source)
      unless source.location.location_type == "receiving_dock"
        raise Error, "Putaway only moves stock from a receiving dock"
      end
      unless source.location.status == "active"
        raise Error, "Source dock #{source.location.code} is #{source.location.status}"
      end
    end

    # Rule 9: damaged stock goes to quarantine; available stock goes to a bin.
    # Rule 11: the target must be active (not blocked).
    def validate_destination!(source)
      target = Location.find(@to_location_id)

      if target.warehouse_id != source.location.warehouse_id
        raise Error, "Target location is in a different warehouse"
      end
      unless target.status == "active"
        raise Error, "Location #{target.code} is #{target.status}"
      end

      if source.stock_status == "damaged"
        unless target.location_type == "quarantine"
          raise Error, "Damaged stock must go to a quarantine location"
        end
      else
        unless target.location_type == "bin"
          raise Error, "Available stock must go to a bin"
        end
      end

      @target = target
    end

    # Find or create the destination balance. The destination keeps the same
    # stock_status as the source: available stays available, damaged stays damaged.
    def destination_balance!(source)
      balance = InventoryBalance.find_or_create_by!(
        item_id: source.item_id,
        location_id: @target.id,
        stock_status: source.stock_status
      ) { |b| b.quantity = 0 }
      balance
    end
  end
end