module ChatEngine
  module Api
    module V1
      module Seller
        class ConversationsController < BaseController

          before_action :set_conversation, only: [:show]

          # GET /chat/api/v1/seller/conversations
          def index
            conversations = visible_conversations
              .order(
                Arel.sql(
                  "last_message_at DESC NULLS LAST, created_at DESC"
                )
              )

            render json: {
              conversations: conversations.map do |conversation|
                serialize_conversation(conversation).merge(
                  last_message: last_message_for(conversation)
                )
              end
            }
          end

          # GET /chat/api/v1/seller/conversations/:id
          def show
            render json: {
              conversation: serialize_conversation(@conversation)
            }
          end

          private

          def set_conversation
            @conversation = find_conversation(params[:id])
          end

          def last_message_for(conversation)
            message = conversation.messages
              .order(created_at: :desc, id: :desc)
              .first

            return nil unless message

            serialize_message(message)
          end
        end
      end
    end
  end
end