module ChatEngine
  module Api
    module V1
      module Customer
        class MessagesController < BaseController

          before_action :require_conversation!

          POLL_TIMEOUT = 20
          POLL_INTERVAL = 1

          # Existing index and create actions remain unchanged.

          # GET /chat/api/v1/customer/conversation/messages/poll
          def poll
            after_id = params[:after_id].to_i
            after_id = [after_id, 0].max

            deadline = Process.clock_gettime(
              Process::CLOCK_MONOTONIC
            ) + POLL_TIMEOUT

            messages = []

            loop do
              messages = current_conversation.messages
                .where("id > ?", after_id)
                .order(:id)
                .limit(100)
                .to_a

              break if messages.any?

              break if Process.clock_gettime(
                Process::CLOCK_MONOTONIC
              ) >= deadline

              sleep POLL_INTERVAL
            end

            render json: {
              messages: messages.map do |message|
                serialize_message(message)
              end,
              last_message_id: messages.last&.id || after_id
            }
          end

          # GET /chat/api/v1/customer/conversation/messages
          def index
            messages = current_conversation.messages
              .order(:created_at, :id)

            render json: {
              messages: messages.map do |message|
                serialize_message(message)
              end
            }
          end

          # POST /chat/api/v1/customer/conversation/messages
          def create
            conversation = current_conversation

            message = nil

            conversation.with_lock do
              if conversation.status == "closed"
                return render_error(
                  "conversation_closed",
                  "This conversation is closed.",
                  status: :forbidden
                )
              end

              message = conversation.messages.build(
                message_params
              )

              message.sender_role = "customer"
              message.sender = nil

              unless message.save
                return render json: {
                  error: {
                    code: "validation_error",
                    message: "Message could not be saved",
                    details: message.errors.to_hash
                  }
                }, status: :unprocessable_entity
              end

              conversation.update!(
                last_message_at: message.created_at
              )
            end

            render json: {
              message: serialize_message(message),
              conversation: serialize_conversation(conversation)
            }, status: :created
          end

          private

          def message_params
            params.require(:message).permit(
              :body,
              :message_type,
              :attachment
            )
          end
        end
      end
    end
  end
end