
require "sinatra/base"
require 'sinatra/activerecord'
require "json"

require_relative "routes/inventory.rb"

class InventoryService < Sinatra::Base
  register InventoryApp::Routes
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

  before do
    content_type :json
  end

  get "/health" do
    {
      service: "inventory_service",
      status: "ok"
    }.to_json
  end

end
