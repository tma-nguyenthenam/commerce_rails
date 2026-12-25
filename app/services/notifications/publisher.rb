require "aws-sdk-sqs"
require "json"

module Notifications
  class Publisher
    def initialize(client: nil)
      @client = client || Aws::SQS::Client.new(
        region: ENV.fetch("AWS_REGION"),
        access_key_id: ENV.fetch("AWS_ACCESS_KEY_ID"),
        secret_access_key: ENV.fetch("AWS_SECRET_ACCESS_KEY"),
        endpoint: ENV.fetch("SQS_ENDPOINT")
      )
    end

    def publish(payload)
      response = @client.send_message(
        queue_url: ENV.fetch("SQS_QUEUE_URL"),
        message_body: payload.to_json
      )

      response.message_id
    end
  end
end
