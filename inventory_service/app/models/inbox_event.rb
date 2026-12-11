
class InboxEvent < ActiveRecord::Base
  self.primary_key = nil

  validates :event_id, presence: true
  validates :consumer, presence: true
end


