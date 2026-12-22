module ChatEngine
  module Api
    module V1
      module Customer
        class ConversationsController < BaseController

          before_action :require_conversation!, only: [:show]

          # GET /chat/api/v1/customer/conversation
          def show
            render json: {
              conversation: serialize_conversation(current_conversation)
            }
          end

          # POST /chat/api/v1/customer/conversation
          def create
            if current_conversation
              return render json: {
                conversation: serialize_conversation(current_conversation)
              }, status: :ok
            end

            conversation = Conversation.new(
              conversation_params
            )

            if conversation.save
              session[:conversation_id] = conversation.id

              render json: {
                conversation: serialize_conversation(conversation)
              }, status: :created
            else
              render json: {
                error: {
                  code: "validation_error",
                  message: "Conversation could not be created",
                  details: conversation.errors.to_hash
                }
              }, status: :unprocessable_entity
            end
          end

          private

          def conversation_params
            params.require(:conversation).permit(
              :customer_name,
              :customer_email
            )
          end
        end
      end
    end
  end
end