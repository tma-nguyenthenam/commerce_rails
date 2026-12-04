class Warehouse < ActiveRecord::Base
  has_many :locations, dependent: :restrict_with_error
  has_many :inbound_shipments
  has_many :fulfillment_orders

  validates :code, presence: true, uniqueness: true,
                   format: { with: /\A[A-Z0-9-]+\z/, message: "uppercase letters, digits and dashes only" }
  validates :name, presence: true
  validates :timezone, presence: true

  scope :active, -> { where(active: true) }

  def receiving_dock
    locations.find_by!(location_type: "receiving_dock")
  end
end
