require "digest"
require "openssl"
require_relative "../karafka"

class InventoryApp < Sinatra::Base
  # Demo-only, in-memory OTP storage. It is lost on restart and won't be shared
  # between multiple app processes.
  OTP_STORE = {}
  OTP_MUTEX = Mutex.new

  get "/login" do
    @message = session.delete(:login_message)
    @step = params[:step].presence || 'request-code'
    @username = session[:login_username] if @step == "verify-code"

    erb :"auth/login", :layout => :auth_layout
  end

  # POST /login/send-code
  post "/login/send-code" do
    username = params[:username].to_s.strip
    session[:login_username] = username
    user = User.find_by(username: username)

    # Keep the response generic so it doesn't reveal whether the account exists.
    session[:login_message] = "If that account exists, a login code has been sent."

    if user
      code = format("%06d", SecureRandom.random_number(1_000_000))
      key = user.id.to_s

      OTP_MUTEX.synchronize do
        OTP_STORE[key] = {
          digest: Digest::SHA256.hexdigest(code),
          expires_at: Time.now + 10 * 60,
          attempts: 0
        }
      end

      session[:otp_user_id] = user.id

      # Development simulation only. Don't log authentication codes in production.
      # warn "[DEV OTP] username=#{user.username} code=#{code}"

      Karafka.producer.produce_async(
        topic: 'mailer.login-code',
        payload: { user: user, code: code }.to_json
      )
    else
      session.delete(:otp_user_id)
    end

    redirect "/login?step=verify-code"
  end

  # POST /login/verify
  post "/login/verify" do
    username = params[:username].to_s.strip
    code = params[:code].to_s.strip
    user = User.find_by(username: username)

    valid = false

    if user && session[:otp_user_id].to_s == user.id.to_s
      key = user.id.to_s
      submitted_digest = Digest::SHA256.hexdigest(code)

      valid = OTP_MUTEX.synchronize do
        otp = OTP_STORE[key]

        if otp.nil? || Time.now >= otp[:expires_at] || otp[:attempts] >= 5
          OTP_STORE.delete(key)
          false
        else
          otp[:attempts] += 1

          matches = OpenSSL.fixed_length_secure_compare(
            otp[:digest],
            submitted_digest
          )

          OTP_STORE.delete(key) if matches || otp[:attempts] >= 5
          matches
        end
      end
    end

    if valid
      session.clear
      session[:user_id] = user.id
      session[:username] = user.username
      user.last_login = Time.now.iso8601
      user.save
      redirect "/"
    else
      session[:login_message] = "Invalid or expired code. Please request a new one."
      redirect "/login?step=verify-code"
    end
  end

  post "/logout" do
    session.clear
    redirect "/login"
  end
end