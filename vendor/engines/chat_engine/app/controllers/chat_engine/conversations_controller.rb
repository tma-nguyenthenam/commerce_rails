module ChatEngine
  class ConversationsController < ApplicationController
    before_action :user_signed_in?,
      only: %i[seller_index seller_show seller_create_message]

    # before_action :require_seller!,
    #   only: %i[seller_index seller_show seller_create_message]

    def new
      @conversation = Conversation.new
    end

    # Customer submits their name and email to start a chat.
    def create
      @conversation = Conversation.new(conversation_params)

      if @conversation.save
        session[:conversation_id] = @conversation.id
        redirect_to chat_path
      else
        render :new, status: :unprocessable_entity
      end
    end

    # Show the conversation belonging to this browser session.
    def show
      session[:conversation_id] = 3
      @conversation = customer_conversation
      return redirect_to new_chat_path unless @conversation

      @messages = @conversation.messages.order(:created_at)
      @message = @conversation.messages.build
    end

    # Customer sends a text, image, or sticker.
    def create_message
      @conversation = customer_conversation
      return redirect_to new_chat_path unless @conversation
      return head :forbidden if @conversation.status == "closed"

      @message = @conversation.messages.build(message_params)
      @message.sender_role = "customer"

      if @message.save
        @conversation.update!(last_message_at: @message.created_at)
        redirect_to chat_path
      else
        @messages = @conversation.messages.order(:created_at)
        render :show, status: :unprocessable_entity
      end
    end

    # Seller inbox. Shows unassigned chats and chats assigned to this seller.
    def seller_index
      @conversations = Conversation
        .where(seller_id: current_user.id)
        .or(Conversation.where(seller_id: nil))
        .order(Arel.sql("last_message_at DESC NULLS LAST, created_at DESC"))
    end

    def seller_show
      @conversation = visible_to_current_seller.find(params[:id])
      @messages = @conversation.messages.order(:created_at)
      @message = @conversation.messages.build
    end

    # Seller sends a text, image, or sticker.
    def seller_create_message
      @conversation = visible_to_current_seller.find(params[:id])

      @conversation.with_lock do
        # Claim the conversation when the first seller replies.
        @conversation.update!(seller: current_user) if @conversation.seller_id.nil?

        @message = @conversation.messages.build(message_params)
        @message.sender = current_user
        @message.sender_role = "seller"

        if @message.save
          @conversation.update!(last_message_at: @message.created_at)
        end
      end

      if @message.persisted?
        redirect_to seller_conversation_path(@conversation)
      else
        @messages = @conversation.messages.order(:created_at)
        render :seller_show, status: :unprocessable_entity
      end
    end

    private

    def conversation_params
      params.require(:conversation).permit(:customer_name, :customer_email)
    end

    def message_params
      params.require(:message).permit(:body, :message_type, :attachment)
    end

    def customer_conversation
      return unless session[:conversation_id]

      Conversation.find_by(id: session[:conversation_id])
    end

    def visible_to_current_seller
      Conversation
        .where(seller_id: [current_user.id, nil])
    end

    def require_seller!
      return if current_user&.seller?

      head :forbidden
    end
  end
end