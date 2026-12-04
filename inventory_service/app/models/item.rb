class Item < ActiveRecord::Base
  UNITS          = %w[each box kg].freeze
  STATUSES       = %w[active discontinued].freeze
  TRACKING_TYPES = %w[none].freeze   # expand when serial tracking is added

  has_many :inventory_balances, dependent: :restrict_with_error
  has_many :stock_movements
  has_many :inbound_lines
  has_many :fulfillment_lines

  validates :sku, presence: true, uniqueness: true,
                  format: { with: /\A[A-Za-z0-9._-]+\z/ }
  validates :name, presence: true
  validates :unit_of_measure, inclusion: { in: UNITS }
  validates :tracking_type, inclusion: { in: TRACKING_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validates :weight_g, :length_mm, :width_mm, :height_mm,
            numericality: { only_integer: true, greater_than: 0 }, allow_nil: true

  scope :active, -> { where(status: "active") }

  # Called from the product.created / product.updated consumer.
  # Only SKU, name and product_id are synced; prices stay in web.
  def self.sync_from_product!(sku:, name:, product_id:)
    item = find_or_initialize_by(sku: sku)
    item.name = name
    item.product_id = product_id
    item.save!
    item
  end
end