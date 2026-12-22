module ChatEngine
  class Conversation < ApplicationRecord
    belongs_to :seller, class_name: "User", optional: true

    has_many :messages, dependent: :destroy

    validates :customer_name, presence: true
    validates :status, inclusion: { in: %w[open closed] }

    scope :open, -> { where(status: "open") }
  end
end