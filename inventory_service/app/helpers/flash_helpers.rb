module FlashHelpers
  def flash
    session[:flash] ||= {}
  end

  def flash_now(key, message)
    flash[key.to_sym] = message
  end

  def consume_flash
    session.delete(:flash) || {}
  end
end