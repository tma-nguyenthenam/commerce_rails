module ChatEngine
  module AuthenticationConcern
    extend ActiveSupport::Concern

    included do
      before_action :authenticate_user!
    end

    private

    def authenticate_user!
      unless current_user
        false
        # redirect_to fallback_sign_in_path
      end
    end

    def current_user
      @current_user ||= User.find_by(id: session[:user_id]) if session[:user_id]
    end

    def user_signed_in?
      current_user.present?
    end

    def fallback_sign_in_path
      if respond_to?(:login_path)
        login_path
      elsif respond_to?(:new_user_session_path)
        new_user_session_path
      else
        main_app.root_path
      end
    end
  end
end