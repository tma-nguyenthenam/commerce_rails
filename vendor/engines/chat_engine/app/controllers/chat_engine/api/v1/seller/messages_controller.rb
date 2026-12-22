module ChatEngine
  module Api
    module V1
      module Seller
        class MessagesController < BaseController

          before_action :set_conversation

          POLL_TIMEOUT = 20
          POLL_INTERVAL = 1

          # Existing index and create actions remain unchanged.

          # GET /chat/api/v1/seller/conversations/:conversation_id/messages/poll
          def poll
            after_id = [params[:after_id].to_i, 0].max

            deadline = Process.clock_gettime(
              Process::CLOCK_MONOTONIC
            ) + POLL_TIMEOUT

            messages = []

            loop do
              # Recheck ownership while the request remains open.
              unless Conversation
                       .where(id: @conversation.id)
                       .where(seller_id: [current_user.id, nil])
                       .exists?
                return render_error(
                  "conversation_unavailable",
                  "Conversation is no longer accessible",
                  status: :forbidden
                )
              end

              messages = @conversation.messages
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

          # GET /chat/api/v1/seller/conversations/:conversation_id/messages
          def index
            messages = @conversation.messages
              .order(:created_at, :id)

            render json: {
              messages: messages.map do |message|
                serialize_message(message)
              end
            }
          end

          # POST /chat/api/v1/seller/conversations/:conversation_id/messages
          def create
            message = nil

            @conversation.with_lock do
              if @conversation.seller_id.present? &&
                 @conversation.seller_id != current_user.id

                return render_error(
                  "conversation_unavailable",
                  "This conversation belongs to another seller",
                  status: :forbidden
                )
              end

              if @conversation.status == "closed"
                return render_error(
                  "conversation_closed",
                  "Cannot reply to a closed conversation",
                  status: :forbidden
                )
              end

              message = @conversation.messages.build(message_params)

              message.sender = current_user
              message.sender_role = "seller"

              # Validate before claiming the conversation.
              unless message.valid?
                return render json: {
                  error: {
                    code: "validation_error",
                    message: "Message could not be saved",
                    details: message.errors.to_hash
                  }
                }, status: :unprocessable_entity
              end

              # Claim conversation on first seller reply.
              if @conversation.seller_id.nil?
                @conversation.seller = current_user
              end

              message.save!

              @conversation.update!(
                last_message_at: message.created_at
              )
            end

            render json: {
              message: serialize_message(message),
              conversation: serialize_conversation(@conversation)
            }, status: :created

          rescue ActiveRecord::RecordInvalid => e
            render json: {
              error: {
                code: "validation_error",
                message: "Message could not be saved",
                details: e.record.errors.to_hash
              }
            }, status: :unprocessable_entity
          end

          private

          def set_conversation
            @conversation = find_conversation(params[:conversation_id])
          end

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