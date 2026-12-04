class FulfillmentLine < ActiveRecord::Base
  belongs_to :fulfillment_order
  belongs_to :item
  has_many   :allocations, dependent: :restrict_with_error

  validates :quantity_requested, numericality: { only_integer: true, greater_than: 0 }
  validates :quantity_allocated, :quantity_picked, :quantity_packed,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :item_id, uniqueness: { scope: :fulfillment_order_id }
  validate  :quantities_are_ordered

  # Remaining work, used by the pick and pack views.
  def remaining_to_allocate
    quantity_requested - quantity_allocated
  end

  def remaining_to_pick
    quantity_allocated - quantity_picked
  end

  def remaining_to_pack
    quantity_picked - quantity_packed
  end

  def fully_allocated?
    quantity_allocated == quantity_requested
  end

  def fully_picked?
    quantity_picked == quantity_allocated
  end

  def fully_packed?
    quantity_packed == quantity_requested
  end

  # Called by the allocate service after it writes allocations for this line.
  # Allocation is not a simple increment: the service must also decrement
  # available balances. This just records the total that was held.
  def record_allocation!(quantity)
    if quantity <= 0
      raise ArgumentError, "allocation quantity must be positive"
    end
    if quantity_allocated + quantity > quantity_requested
      raise ArgumentError, "would over-allocate: #{quantity_allocated} + #{quantity} > #{quantity_requested}"
    end
    update!(quantity_allocated: quantity_allocated + quantity)
  end

  # Called by the pick service after a pick allocation is completed.
  def record_pick!(quantity)
    if quantity <= 0
      raise ArgumentError, "pick quantity must be positive"
    end
    if quantity_picked + quantity > quantity_allocated
      raise ArgumentError, "pick exceeds allocated quantity"
    end
    update!(quantity_picked: quantity_picked + quantity)
  end

  # Called by the pack service when items are assigned to a package.
  def record_pack!(quantity)
    if quantity <= 0
      raise ArgumentError, "pack quantity must be positive"
    end
    if quantity_packed + quantity > quantity_picked
      raise ArgumentError, "pack exceeds picked quantity"
    end
    update!(quantity_packed: quantity_packed + quantity)
  end

  # Called on shipment.cancelled to reverse packing.
  def unpack_all!
    update!(quantity_packed: 0)
  end

  private

  def quantities_are_ordered
    if quantity_allocated > quantity_requested
      errors.add(:quantity_allocated, "cannot exceed requested quantity")
    end
    if quantity_picked > quantity_allocated
      errors.add(:quantity_picked, "cannot exceed allocated quantity")
    end
    if quantity_packed > quantity_picked
      errors.add(:quantity_packed, "cannot exceed picked quantity")
    end
  end
end