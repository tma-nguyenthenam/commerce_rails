class FulfillmentOrder < ActiveRecord::Base
  class InvalidTransition < StandardError; end

  STATUSES = %w[pending allocated picking packed ready_to_ship shipped cancelled].freeze

  # Statuses where stock is already held and must be released on cancel.
  ACTIVE_STATUSES = %w[allocated picking packed ready_to_ship].freeze
  TERMINAL_STATUSES = %w[shipped cancelled].freeze

  belongs_to :warehouse
  has_many :fulfillment_lines, dependent: :destroy
  has_many :allocations, through: :fulfillment_lines
  has_many :fulfillment_packages, dependent: :destroy
  has_many :fulfillment_package_items, through: :fulfillment_packages

  validates :order_id, presence: true,
                       uniqueness: { scope: :warehouse_id, message: "already has a fulfillment order at this warehouse" }
  validates :status, inclusion: { in: STATUSES }
  validates :shipment_ref, uniqueness: true, allow_nil: true
  validate  :shipment_ref_only_when_packed

  scope :open,     -> { where.not(status: TERMINAL_STATUSES) }
  scope :active,   -> { where(status: ACTIVE_STATUSES) }
  scope :pending,  -> { where(status: "pending") }
  scope :packed,   -> { where(status: "packed") }
  scope :ready,    -> { where(status: "ready_to_ship") }
  scope :shipped,  -> { where(status: "shipped") }
  scope :with_shipment_ref, -> { where.not(shipment_ref: nil) }

  def terminal?
    TERMINAL_STATUSES.include?(status)
  end

  def cancellable?
    !terminal? && status != "shipped"
  end

  # Number of units still to pick or pack, useful for the queue view.
  def units_remaining_to_pick
    fulfillment_lines.sum { |l| l.quantity_allocated - l.quantity_picked }
  end

  def units_remaining_to_pack
    fulfillment_lines.sum { |l| l.quantity_picked - l.quantity_packed }
  end

  # --- State transitions ---------------------------------------------------

  # pending -> allocated, after the allocate service has written allocations.
  def mark_allocated!
    transition!(
      from: %w[pending],
      to: "allocated",
      guard: -> { fulfillment_lines.any? { |l| l.quantity_allocated.positive? } },
      guard_message: "no lines were allocated"
    )
  end

  # allocated -> picking, once the picker opens the pick list.
  def mark_picking!
    transition!(from: %w[allocated], to: "picking")
  end

  # picking -> packed, when every line is fully packed.
  def mark_packed!
    transition!(
      from: %w[picking packed],
      to: "packed",
      guard: -> { fully_packed? },
      guard_message: "not all lines are fully packed"
    )
    update!(packed_at: Time.current) if packed_at.nil?
  end

  # packed -> ready_to_ship, after fulfillment.ready_to_ship is published
  # and the shipment service has assigned a shipment ref (or before, if
  # your flow sends the event without a ref).
  def mark_ready_to_ship!(shipment_ref: nil)
    transition!(
      from: %w[packed ready_to_ship],
      to: "ready_to_ship"
    )
    update!(shipment_ref: shipment_ref) if shipment_ref.present? && self.shipment_ref != shipment_ref
  end

  # ready_to_ship -> shipped, on shipment.picked_up.
  def mark_shipped!(at: Time.current)
    transition!(from: %w[ready_to_ship packed], to: "shipped")
    update!(shipped_at: at)
  end

  # Any non-terminal -> cancelled.
  def mark_cancelled!
    transition!(from: ACTIVE_STATUSES + %w[pending], to: "cancelled")
  end

  def fully_packed?
    fulfillment_lines.all? { |l| l.quantity_packed == l.quantity_requested }
  end

  def fully_picked?
    fulfillment_lines.all? { |l| l.quantity_picked == l.quantity_allocated }
  end

  def mark_shipped!
    update!(status: "shipped")
  end

  private

  def transition!(from:, to:, guard: nil, guard_message: nil)
    from = Array(from)
    unless from.include?(status)
      raise InvalidTransition, "cannot move from #{status} to #{to}"
    end
    if guard && !instance_exec(&guard)
      raise InvalidTransition, guard_message || "transition guard failed"
    end
    update!(status: to)
  end

  def shipment_ref_only_when_packed
    return if shipment_ref.blank?
    return if %w[packed ready_to_ship shipped].include?(status)
    errors.add(:shipment_ref, "can only be set after packing")
  end
end