class User < ActiveRecord::Base
  validates :email, :username, presence: true
  validates :email, uniqueness: true
  validates :username, uniqueness: true
end
