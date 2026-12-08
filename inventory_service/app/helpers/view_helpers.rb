module ViewHelpers
  def h(text)
    Rack::Utils.escape_html(text.to_s)
  end

  def number(n)
    n.to_i.to_s
  end

  def datetime_local(dt)
    dt&.strftime("%Y-%m-%dT%H:%M")
  end

  def warehouse_tz
    @warehouse&.timezone || "Asia/Ho_Chi_Minh"
  end

  def format_time(dt)
    return "—" unless dt
    dt.in_time_zone(warehouse_tz).strftime("%Y-%m-%d %H:%M")
  end

  def status_badge(status)
    css = case status.to_s
          when "expected", "pending", "created" then "badge-gray"
          when "receiving", "picking", "allocated", "awaiting_pickup" then "badge-blue"
          when "received", "packed", "ready_to_ship", "booked" then "badge-yellow"
          when "closed", "shipped", "picked_up", "delivered" then "badge-green"
          when "cancelled", "blocked", "discontinued" then "badge-red"
          else "badge-gray"
          end
    %(<span class="badge #{css}">#{h(status)}</span>)
  end

  def nav_link(path, label)
    active = @current_path == path || @current_path.start_with?(path + "/")
    cls = active ? "nav-link nav-link-active" : "nav-link"
    %(<a href="#{h path}" class="#{cls}">#{h label}</a>)
  end

  def csrf_token
    session[:csrf] ||= SecureRandom.hex(32)
  end

  def csrf_tag
    %(<input type="hidden" name="authenticity_token" value="#{csrf_token}">)
  end

  def verify_csrf!
    token = params[:authenticity_token]
    halt 403, "CSRF token invalid" unless token && Rack::Utils.secure_compare(token, csrf_token.to_s)
  end

  def generate_avatar_initial(name)
    parts = name.to_s.split
    first_initial = parts.first[0].upcase
    last_initial = parts.last[0].upcase
    "#{first_initial}#{last_initial}"
  end
end