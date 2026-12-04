require 'sinatra'
require 'sinatra/activerecord'

set :database_file, File.expand_path('../../config/database.yml', __dir__)