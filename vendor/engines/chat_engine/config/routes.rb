ChatEngine::Engine.routes.draw do
  # Customer: enter details, then chat
  get  "/new",                             to: "conversations#new",                   as: :new_chat
  post "/chat",                             to: "conversations#create",                as: :create_chat
  get  "/chat/current",                     to: "conversations#show",                  as: :chat
  post "/chat/current/messages",            to: "conversations#create_message",        as: :chat_messages

  # Seller inbox and replies
  get  "/seller",                            to: "conversations#seller_index",          as: :seller
  get  "/seller/conversations/:id",          to: "conversations#seller_show",           as: :seller_conversation
  post "/seller/conversations/:id/messages", to: "conversations#seller_create_message", as: :seller_conversation_messages

  namespace :api do
    namespace :v1 do
      namespace :seller do
        resources :conversations, only: [:index, :show] do
          resources :messages, only: [:index, :create] do
            collection do
              get :poll
            end
          end
        end
      end
      namespace :customer do
        resource :conversation, only: [:show, :create] do
          resources :messages, only: [:index, :create]  do
            collection do
              get :poll
            end
          end
        end
      end
    end
  end
end
