require "aws-sdk-sqs"
class SendConfirmationJob < ApplicationJob
  queue_as :default

  retry_on Aws::SQS::Errors::ServiceError,
           wait: :polynomially_longer,
           attempts: 5

  def perform(order_id)
    order = Order.find(order_id)

    message_id = Notifications::Publisher.new.publish(
      event: "order.confirmation_requested",
      order_id: order.id
    )

    Rails.logger.info(
      "[SendConfirmationJob] Published order ##{order.id}, message_id=#{message_id}"
    )
  end
end
