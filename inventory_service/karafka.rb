ENV['RACK_ENV'] ||= 'development'

require 'karafka'
require 'json'
require 'active_record'
require 'sinatra/activerecord'
require 'securerandom'
require_relative 'lib/app_logger'

Dir[File.join(__dir__, "app", "models", "*.rb")].sort.each { |f| require f }
Dir[File.join(__dir__, "app", "consumers", "*.rb")].sort.each { |f| require f }

class KarafkaApp < Karafka::App
  setup do |config|
    config.client_id = 'inventory_service'
    config.kafka = { 'bootstrap.servers': ENV.fetch('KAFKA_BROKERS', 'localhost:9092') }
    config.consumer_persistence = !Sinatra::Base.development?
    config.group_id = 'inventory_service_consumer'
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
    topic 'mailer.login-code' do
      consumer SendLoginCodeConsumer
    end
    topic 'products.changed' do
      consumer ProductChangedConsumer
    end
    topic 'order.placed' do
      consumer OrderPlacedConsumer
    end
  end
end
