module ChatEngine
  module Api
    module V1
      module Customer
        class BaseController < ApplicationController

          private

          def current_conversation
            return unless session[:conversation_id]

            @current_conversation ||= Conversation.find_by(
              id: session[:conversation_id]
            )
          end

          def require_conversation!
            return if current_conversation

            render json: {
              error: {
                code: "conversation_not_found",
                message: "Please start a conversation first."
              }
            }, status: :not_found
          end

          def render_error(code, message, status:)
            render json: {
              error: {
                code: code,
                message: message
              }
            }, status: status
          end

          def serialize_conversation(conversation)
            {
              id: conversation.id,
              customer_name: conversation.customer_name,
              customer_email: conversation.customer_email,
              status: conversation.status,
              seller_id: conversation.seller_id,
              created_at: conversation.created_at,
              updated_at: conversation.updated_at,
              last_message_at: conversation.last_message_at
            }
          end

          def serialize_message(message)
            {
              id: message.id,
              conversation_id: message.conversation_id,
              body: message.body,
              message_type: message.message_type,
              sender_role: message.sender_role,
              sender_id: message.sender_id,
              created_at: message.created_at
            }
          end
        end
      end
    end
  end
end