module ChatEngine
  class InstallGenerator < Rails::Generators::Base
    include Rails::Generators::Migration
    
    source_root File.expand_path('templates', __dir__)

    desc "Copies ChatEngine migrations to your application"
    
    def copy_migrations
      say_status("copying", "migrations")
      
      migration_template "migrations/create_chat_engine_conversations.rb", 
                         "db/migrate/create_chat_engine_conversations.rb"
      
      # Add a small delay to ensure different timestamps
      sleep 1
      
      migration_template "migrations/create_chat_engine_messages.rb", 
                         "db/migrate/create_chat_engine_messages.rb"
    end

    def self.next_migration_number(dirname)
      Time.now.utc.strftime("%Y%m%d%H%M%S".freeze)
    end
  end
end