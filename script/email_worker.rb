$stdout.sync = true
$stderr.sync = true

require_relative "../config/environment"

puts "[EmailWorker] Started"
puts "[EmailWorker] Listening to SQS..."

worker = EmailWorker.new

loop do
  begin
    worker.perform_once
  rescue StandardError => e
    Rails.logger.error(
      "[EmailWorker] #{e.class}: #{e.message}"
    )

    puts "[EmailWorker] Error: #{e.class} - #{e.message}"
    sleep 5
  end
end
