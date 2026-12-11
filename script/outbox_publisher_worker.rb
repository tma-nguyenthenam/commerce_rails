
#!/usr/bin/env ruby

$stdout.sync = true
$stderr.sync = true

poll_interval = ENV.fetch("OUTBOX_POLL_INTERVAL", "2").to_f
batch_size = ENV.fetch("OUTBOX_BATCH_SIZE", "100").to_i

puts "=========================================="
puts "[outbox-worker] WORKER STARTED"
puts "[outbox-worker] Environment: #{Rails.env}"
puts "[outbox-worker] Database: #{ActiveRecord::Base.connection_db_config.database}"
puts "[outbox-worker] Kafka brokers: #{ENV.fetch('KAFKA_BROKERS', 'localhost:9092')}"
puts "[outbox-worker] Poll interval: #{poll_interval}s"
puts "[outbox-worker] Batch size: #{batch_size}"
puts "=========================================="

loop do
  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  begin
    puts ""
    puts "Checking Outbox at #{Time.now.getlocal("+07:00")}"

    OutboxPublisher.new.publish_pending(limit: batch_size)

    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

    puts "[outbox-worker] Poll completed in #{elapsed.round(3)}s"
    puts "[outbox-worker] Sleeping for #{poll_interval}s"

  rescue StandardError => e
    warn "[outbox-worker] UNEXPECTED ERROR"
    warn "[outbox-worker] #{e.class}: #{e.message}"
    warn e.backtrace.first(10).join("\n") if e.backtrace
  end

  sleep poll_interval
end
