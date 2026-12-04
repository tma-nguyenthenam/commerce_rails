class Allocation < ActiveRecord::Base
  STATUSES = %w[allocated picked packed shipped released].freeze

  # Statuses that still hold stock (and so can still be picked, packed, or released).
  LIVE_STATUSES = %w[allocated picked packed].freeze

  belongs_to :fulfillment_line
  belongs_to :balance, class_name: "InventoryBalance", foreign_key: :balance_id

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :status, inclusion: { in: STATUSES }

  scope :live,     -> { where(status: LIVE_STATUSES) }
  scope :allocated, -> { where(status: "allocated") }
  scope :picked,   -> { where(status: "picked") }
  scope :packed,   -> { where(status: "packed") }
  scope :expired,  -> { allocated.where("expires_at < ?", Time.current) }

  def live?
    LIVE_STATUSES.include?(status)
  end

  def expired?
    status == "allocated" && expires_at.present? && expires_at < Time.current
  end

  def fulfillment_order
    fulfillment_line.fulfillment_order
  end

  def item
    fulfillment_line.item
  end

  def location
    balance.location
  end

  # --- State transitions ---------------------------------------------------
  # These do NOT touch inventory_balances. Balance changes and stock_movement
  # rows are written by the services inside the same transaction. The methods
  # below only advance the allocation row.

  def mark_picked!
    update!(status: "picked")
  end

  def mark_packed!
    update!(status: "packed")
  end

  def mark_shipped!
    update!(status: "shipped")
  end

  def mark_released!
    update!(status: "released")
  end

  # Shortcut to know if this allocation's stock has been picked at least once.
  def picked?
    %w[picked packed shipped].include?(status)
  end

  # The quantity still to be picked on this allocation. Because the whole
  # allocation is picked at once in the current flow, this is either quantity
  # or zero. Kept as a method so a partial-pick flow can be added later.
  def remaining_to_pick
    return 0 if picked?
    quantity
  end
end