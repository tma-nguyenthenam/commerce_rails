require "chat_engine/version"
require "chat_engine/engine"

module ChatEngine
  class Engine < ::Rails::Engine
    isolate_namespace ChatEngine

    initializer "chat_engine.active_record" do
      Rails.application.config.to_prepare do
        # Optional: run any setup on boot
      end
    end

    mattr_accessor :current_user_method
    self.current_user_method = :current_user

    mattr_accessor :user_class_name
    self.user_class_name = "User"

    # Define the configure block interface
    def self.configure
      yield self
    end
  end
end
