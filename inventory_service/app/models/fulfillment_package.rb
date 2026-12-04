class FulfillmentPackage < ActiveRecord::Base
  belongs_to :fulfillment_order
  has_many   :fulfillment_package_items, dependent: :destroy
  has_many   :items, through: :fulfillment_package_items

  validates :package_number, numericality: { only_integer: true, greater_than: 0 }
  validates :package_number, uniqueness: { scope: :fulfillment_order_id }
  validates :length_mm, :width_mm, :height_mm, :weight_g,
            numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validate  :order_not_shipped

  # Convenience: total units in this package.
  def total_units
    fulfillment_package_items.sum(:quantity)
  end

  # Convenience: items summary for the ready_to_ship event payload.
  def items_payload
    fulfillment_package_items.includes(:item).map do |fpi|
      {
        sku: fpi.item.sku,
        quantity: fpi.quantity,
        product_name: fpi.item.name
      }
    end
  end

  # Dimensions and weight need to be set to send to the carrier.
  def complete_dimensions?
    length_mm.present? && width_mm.present? && height_mm.present? && weight_g.present?
  end

  private

  def order_not_shipped
    return if fulfillment_order.nil?
    if %w[shipped cancelled].include?(fulfillment_order.status)
      errors.add(:base, "cannot change packages on a #{fulfillment_order.status} order")
    end
  end
end