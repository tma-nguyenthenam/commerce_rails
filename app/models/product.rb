require "securerandom"

class Product < ApplicationRecord
  has_many :order_items, dependent: :restrict_with_error
  belongs_to :category, optional: true
  has_one_attached :image

  # ── Bước 8: giai đoạn "ghi cả hai cột" (dual-write) ─────────────────────────
  # Trong lúc đổi tên name -> title, code cũ chỉ biết `name`, code mới chỉ biết
  # `title`. Hai cột luôn được giữ đồng bộ để cả hai phiên bản cùng chạy được.
  # Khi sang RELEASE 4 hãy bỏ callback này và thêm: self.ignored_columns += ["name"]
  before_validation :sync_title_and_name

  validates :title, presence: true
  validates :price, numericality: { greater_than_or_equal_to: 0 }
  validates :stock, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  before_validation :generate_slug
  before_validation :generate_sku, on: :create

  # jsonb validation: options must be a Hash
  validate :options_is_valid_hash
  validates :sku, presence: true, uniqueness: true
  after_create :record_product_created_event

  after_update :record_product_updated_event,
              if: :inventory_attributes_changed?
  private

  def sync_title_and_name
    if title_changed? && !name_changed?
      self.name = title      # code mới ghi title -> name theo sau
    elsif name_changed? && !title_changed?
      self.title = name      # code cũ ghi name -> title theo sau
    end
    self.title = name if title.blank?
    self.name = title if name.blank?
  end

  def generate_slug
    if slug.blank? && name.present?
      self.slug = name.parameterize
    elsif slug.present?
      self.slug = slug.parameterize
    end
  end

  def options_is_valid_hash
    unless options.is_a?(Hash)
      errors.add(:options, "must be a JSON object")
    end
  end


  def record_product_created_event
    record_product_event("product.created")
  end

  def record_product_updated_event
    record_product_event("product.updated")
  end

  def inventory_attributes_changed?
    saved_change_to_sku? ||
      saved_change_to_title? ||
      saved_change_to_name?
  end

  def record_product_event(event_type)
    OutboxEvent.create!(
      event_id: SecureRandom.uuid,
      aggregate_type: "Product",
      aggregate_id: id.to_s,
      event_type: event_type,
      payload: {
        product_id: id,
        sku: sku,
        name: title
      }
    )
  end

  def generate_sku
    return if sku.present?

    prefix = (title.presence || name).parameterize.upcase
    prefix = prefix.first(20)

    self.sku = "#{prefix}-#{SecureRandom.hex(3).upcase}"
  end

end
