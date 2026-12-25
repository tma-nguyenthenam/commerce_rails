class ProcessedNotification < ApplicationRecord
  belongs_to :order

  validates :idempotency_key, presence: true
  validates :status, presence: true
end