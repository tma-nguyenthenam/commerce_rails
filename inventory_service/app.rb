
require "sinatra/base"
require 'sinatra/activerecord'
require "json"
require 'securerandom'

require_relative 'lib/app_logger'
# Load helpers before routes
Dir[File.join(__dir__, "app", "helpers", "*.rb")].sort.each { |f| require f }
Dir[File.join(__dir__, "app", "models", "*.rb")].sort.each { |f| require f }
Dir[File.join(__dir__, "app", "services", "**", "*.rb")].sort.each { |f| require f }

class InventoryApp < Sinatra::Base; end

Dir[File.join(__dir__, "routes", "*.rb")].sort.each { |f| require f }

class InventoryApp
  helpers ViewHelpers
  register Sinatra::ActiveRecordExtension
  configure :development, :production do
    enable :logging
  end

  configure do
    file = File.new("#{settings.root}/log/#{settings.environment}.log", 'a+')
    file.sync = true
    use Rack::CommonLogger, file
  end
  set :host_authorization, {
    permitted_hosts: [
      "inventory_service",
      "localhost",
      "127.0.0.1"
    ]
  }

  get "/" do
    redirect "/stock"
  end

  # health check
  get "/healthz" do
    content_type :json
    ActiveRecord::Base.connection.execute("SELECT 1")
    {
      service: "inventory_service",
      status: "ok"
    }.to_json
  end

end
