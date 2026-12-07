ENV['RACK_ENV'] ||= 'development'

require 'karafka'
require 'json'
require 'active_record'
require 'sinatra/activerecord'

require_relative 'app/models/base'
require_relative 'app/models/product'
require_relative 'app/consumers/application_consumer'
require_relative 'app/consumers/order_created_consumer'
require_relative 'app/consumers/products_initial_sync_consumer'

class KarafkaApp < Karafka::App
  setup do |config|
    config.client_id = 'inventory_service'
    config.kafka = { 'bootstrap.servers': ENV.fetch('KAFKA_BROKERS', 'localhost:9092') }
    config.consumer_persistence = !Sinatra::Base.development?
    config.group_id = 'commerce_rails_consumer'
  end

  Karafka.monitor.subscribe(
    Karafka::Instrumentation::LoggerListener.new(
      log_polling: true
    )
  )

  Karafka.producer.monitor.subscribe(
    WaterDrop::Instrumentation::LoggerListener.new(
      Karafka.logger,
      log_messages: false
    )
  )

  routes.draw do
    topic 'order.created' do
      consumer OrderCreatedConsumer
    end
    topic 'products.initial-sync' do
      consumer ProductsInitialSyncConsumer
    end
  end
end
