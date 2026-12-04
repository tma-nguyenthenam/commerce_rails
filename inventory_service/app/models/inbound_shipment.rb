class InboundShipment < ActiveRecord::Base
  STATUSES = %w[expected receiving received closed].freeze

  belongs_to :warehouse
  has_many   :inbound_lines, dependent: :destroy

  accepts_nested_attributes_for :inbound_lines, allow_destroy: true

  validates :reference, presence: true, uniqueness: true
  validates :supplier_name, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :awaiting, -> { where(status: %w[expected receiving]) }

  def mark_receiving!
    update!(status: "receiving") if status == "expected"
  end
end