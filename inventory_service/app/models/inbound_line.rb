class InboundLine < ActiveRecord::Base
  belongs_to :inbound_shipment
  belongs_to :item

  validates :expected_quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :received_quantity, :damaged_quantity,
            numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :item_id, uniqueness: { scope: :inbound_shipment_id }
  validate  :not_over_receipt

  def remaining
    expected_quantity - received_quantity - damaged_quantity
  end

  private

  def not_over_receipt
    return if received_quantity + damaged_quantity <= expected_quantity
    errors.add(:base, "received quantity exceeds expected quantity")
  end
end