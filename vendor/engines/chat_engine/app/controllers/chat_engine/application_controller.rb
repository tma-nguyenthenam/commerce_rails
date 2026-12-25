module ChatEngine
  class ApplicationController < ActionController::Base
    include AuthenticationConcern
  end
end
