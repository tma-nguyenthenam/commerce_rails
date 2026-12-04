class StockMovement < ActiveRecord::Base
  MOVEMENT_TYPES = %w[opening_balance receipt putaway allocate deallocate pick pack
                      ship transfer damage return quarantine].freeze

  belongs_to :item
  belongs_to :from_location, class_name: "Location", optional: true
  belongs_to :to_location,   class_name: "Location", optional: true

  validates :movement_type, inclusion: { in: MOVEMENT_TYPES }
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :created_by, presence: true
  validate  :needs_a_location

  scope :for_reference, ->(type, id) { where(reference_type: type, reference_id: id.to_s) }

  # Append-only: once saved, the ledger row cannot be changed or deleted.
  def readonly?
    persisted? || super
  end

  private

  def needs_a_location
    return if from_location_id || to_location_id
    errors.add(:base, "needs a from or to location")
  end
end