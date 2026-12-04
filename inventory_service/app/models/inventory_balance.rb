class InventoryBalance < ActiveRecord::Base
  class InsufficientStock < StandardError; end

  STATUSES = %w[available allocated damaged quarantine in_transit].freeze

  # lock_version is used automatically by ActiveRecord for optimistic locking.

  belongs_to :item
  belongs_to :location
  has_many   :allocations, foreign_key: :balance_id, dependent: :restrict_with_error

  validates :stock_status, inclusion: { in: STATUSES }
  validates :quantity, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :item_id, uniqueness: { scope: %i[location_id stock_status] }

  scope :available, -> { where(stock_status: "available") }

  def increase!(amount)
    update!(quantity: quantity + amount)
  end

  def decrease!(amount)
    raise InsufficientStock, "Only #{quantity} available" if amount > quantity
    update!(quantity: quantity - amount)
  end
end