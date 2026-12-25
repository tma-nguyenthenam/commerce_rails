class ProfilesController < ApplicationController
  before_action :require_login

  MAX_AVATAR_SIZE = 5.megabytes
  ALLOWED_CONTENT_TYPES = %w[
    image/jpeg
    image/png
    image/webp
  ].freeze

  def show
  end

  def update
    uploaded_file = params.dig(:user, :avatar)

    if uploaded_file.blank?
      redirect_to profile_path, alert: "Please select an avatar."
      return
    end

    unless ALLOWED_CONTENT_TYPES.include?(uploaded_file.content_type)
      redirect_to profile_path, alert: "Only JPG, PNG and WebP images are allowed."
      return
    end

    if uploaded_file.size > MAX_AVATAR_SIZE
      redirect_to profile_path, alert: "Avatar must not exceed 5 MB."
      return
    end

    current_user.avatar.attach(uploaded_file)

    redirect_to profile_path, notice: "Avatar updated successfully."
  end

  private

  def require_login
    redirect_to root_path, alert: "Please sign in first." unless user_signed_in?
  end
end