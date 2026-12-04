class FulfillmentPackageItem < ActiveRecord::Base
  belongs_to :fulfillment_package
  belongs_to :item

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :item_id, uniqueness: { scope: :fulfillment_package_id }
  validate  :package_order_matches_line

  private

  # The item must be on the same order as the package. Catches a bad form post
  # before it reaches the database.
  def package_order_matches_line
    return if fulfillment_package.nil? || item.nil?
    order = fulfillment_package.fulfillment_order
    return if order.nil?
    unless order.fulfillment_lines.exists?(item_id: item_id)
      errors.add(:item, "is not on this fulfillment order")
    end
  end
end