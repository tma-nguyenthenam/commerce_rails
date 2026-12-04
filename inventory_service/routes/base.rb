class InventoryApp < Sinatra::Base
  set :root, File.expand_path("../", __dir__)
  set :views, File.join(root, "app", "views")
  set :public_folder, File.join(root, "public")
  set :method_override, true

  enable :sessions
  set :session_secret, ENV.fetch("SESSION_SECRET", "dev-secret-change-me")

  helpers ViewHelpers
  helpers FlashHelpers

  before do
    @warehouse = Warehouse.find_by(active: true) || Warehouse.first
    @current_path = request.path_info
  end

  not_found do
    status 404
    erb :"errors/404", layout: :layout
  end

  error do
    @error = env["sinatra.error"]
    status 500
    erb :"errors/500", layout: :layout
  end
end