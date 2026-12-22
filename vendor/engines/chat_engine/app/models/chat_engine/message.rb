module ChatEngine
  class Message < ApplicationRecord
    belongs_to :conversation
    belongs_to :sender, class_name: "User", optional: true

    has_one_attached :attachment

    validates :sender_role, inclusion: { in: %w[customer seller] }
    validates :message_type, inclusion: { in: %w[text image sticker] }
    validate :content_matches_message_type

    private

    def content_matches_message_type
      if message_type == "text" && body.blank?
        errors.add(:body, "can't be blank for a text message")
      elsif %w[image sticker].include?(message_type) && !attachment.attached?
        errors.add(:attachment, "must be attached for an image or sticker")
      end
    end
  end
end
