require "aws-sdk-sqs"
require "json"

class EmailWorker
  def initialize(client: nil)
    @client = client || Aws::SQS::Client.new(
      region: ENV.fetch("AWS_REGION"),
      access_key_id: ENV.fetch("AWS_ACCESS_KEY_ID"),
      secret_access_key: ENV.fetch("AWS_SECRET_ACCESS_KEY"),
      endpoint: ENV.fetch("SQS_ENDPOINT")
    )

    @queue_url = ENV.fetch("SQS_QUEUE_URL")
  end

  def perform_once
    response = @client.receive_message(
      queue_url: @queue_url,
      max_number_of_messages: 1,
      wait_time_seconds: 5
    )

    message = response.messages.first
    return puts("No messages available") unless message

    payload = JSON.parse(message.body)

    order_id = payload.fetch("order_id")
    idempotency_key = "order_confirmation:#{order_id}"

    order = Order.find(order_id)
    notification = ProcessedNotification.find_or_create_by!(idempotency_key: idempotency_key) do |record|
        record.order_id = order.id
        record.status = "pending"
    end

    if notification.status == "sent"
        @client.delete_message(queue_url: @queue_url, receipt_handle: message.receipt_handle)
        puts "Skipping duplicate notification for order ##{order.id}"
        return
    end

    OrderMailer.confirmation(order).deliver_now

    notification.update!(status: "sent")

    @client.delete_message(
      queue_url: @queue_url,
      receipt_handle: message.receipt_handle
    )

    puts "Email sent for order ##{order.id}"
  rescue StandardError => e
    Rails.logger.error(
      "EmailWorker failed: #{e.class} - #{e.message}"
    )
  end
end
