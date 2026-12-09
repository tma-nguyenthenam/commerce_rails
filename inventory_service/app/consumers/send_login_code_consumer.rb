require "mail"
require 'sinatra'
require "erb"

class SendLoginCodeConsumer < ApplicationConsumer
  def consume
    messages.each do |message|
      send_login_code(message.payload)
    end
  end

  private

  def send_login_code(payload)
    user = payload['user']
    code = payload['code']

    Mail.defaults do
      delivery_method :smtp, {
        address:              ENV.fetch("SMTP_ADDRESS"),
        port:                 ENV.fetch("SMTP_PORT", "587").to_i,
        user_name:            ENV.fetch("SMTP_USERNAME"),
        password:             ENV.fetch("SMTP_PASSWORD"),
        authentication:       :plain,
        enable_starttls_auto: true
      }
    end

    template_path = File.expand_path("../views/mailer/otp_email.erb", __dir__)
    html_body = ERB.new(File.read(template_path)).result_with_hash(
      username: user['display_name'] || user['username'],
      code: code
    )

    Mail.deliver do
      from    ENV.fetch("MAIL_FROM", "no-reply@example.com")
      to      user['email']
      subject code + " - Your Inventory login code"
      html_part do
        content_type "text/html; charset=UTF-8"
        body html_body
      end
    end
  end
end
