class Location < ActiveRecord::Base
  LOCATION_TYPES = %w[zone aisle bin receiving_dock staging packing quarantine shipping_dock].freeze
  STATUSES       = %w[active blocked].freeze

  belongs_to :warehouse
  belongs_to :parent, class_name: "Location", optional: true
  has_many   :children, class_name: "Location", foreign_key: :parent_id, dependent: :restrict_with_error
  has_many   :inventory_balances, dependent: :restrict_with_error

  validates :code, presence: true, uniqueness: { scope: :warehouse_id }
  validates :location_type, inclusion: { in: LOCATION_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validate  :parent_in_same_warehouse

  scope :bins,   -> { where(location_type: "bin") }
  scope :active, -> { where(status: "active") }

  private

  def parent_in_same_warehouse
    return if parent.nil?
    errors.add(:parent, "must be in the same warehouse") if parent.warehouse_id != warehouse_id
  end
end