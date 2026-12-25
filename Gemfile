source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.0.5", ">= 8.0.5.1"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.7"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
# gem "jbuilder"
# Use Redis adapter to run Action Cable in production
# gem "redis", ">= 4.0.1"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

gem "training_pricing_2", path: "./training_pricing_2"

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
# gem "image_processing", "~> 1.2"

# Use Rack CORS for handling Cross-Origin Resource Sharing (CORS), making cross-origin Ajax possible
# gem "rack-cors"

# OmniAuth for authentication
gem "omniauth"
gem "omniauth_openid_connect"
gem "omniauth-rails_csrf_protection"

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  gem "listen", require: false
end

group :development, :test do
  gem "rspec-rails"
  gem "factory_bot_rails"
end
gem "propshaft"
gem "json", "~> 2.15" # json 3.x không tương thích ActiveSupport 8.0 (lỗi quirks_mode khi ghi cookie)

# Kafka
gem "karafka", ">= 2.6.0"

# Local gem for order_pricing
gem "order_pricing", path: "./vendor/gems/order_pricing"
gem "training_admin_engine", path: "./vendor/engines/training_admin_engine"

gem "importmap-rails", "~> 2.2"

gem "turbo-rails", "~> 2.0"
gem "aws-sdk-s3", require: false
gem "aws-sdk-sqs", require: false

gem "chat_engine", path: "./vendor/engines/chat_engine"