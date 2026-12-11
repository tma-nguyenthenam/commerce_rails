class OutboxEvent < ApplicationRecord
  validates :event_id, presence: true, uniqueness: true
  validates :aggregate_type, presence: true
  validates :aggregate_id, presence: true
  validates :event_type, presence: true
  validates :payload, presence: true

  scope :pending, -> { where(published_at: nil) }
end
