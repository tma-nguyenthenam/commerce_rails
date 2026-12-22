module ChatEngine
  module Api
    module V1
      module Seller
        class BaseController < ApplicationController
          before_action :authenticate_seller!

          private

          def authenticate_seller!
            return if current_user&.uid?
            # return if current_user&.seller?

            if current_user
              render json: {
                error: {
                  code: "forbidden",
                  message: "Seller access required"
                }
              }, status: :forbidden
            else
              render json: {
                error: {
                  code: "unauthorized",
                  message: "Authentication required"
                }
              }, status: :unauthorized
            end
          end

          def visible_conversations
            Conversation
              .where(seller_id: current_user.id)
              .or(
                Conversation.where(seller_id: nil)
              )
          end

          def find_conversation(id)
            visible_conversations.find(id)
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
              last_message_at: conversation.last_message_at,
              created_at: conversation.created_at,
              updated_at: conversation.updated_at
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