require "action_controller"
require "action_dispatch"
require "rack/mock"
require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.execute("CREATE TABLE notes (id INTEGER PRIMARY KEY)")
class Note < ActiveRecord::Base; end
Note.create!(id:7)
routes = ActionDispatch::Routing::RouteSet.new
endpoint = ->(env) do
  req = ActionDispatch::Request.new(env)
  key = req.path_parameters.key?(:user_id) ? :user_id : :id
  value = ActionController::Parameters.new(req.parameters)[key]
  result = Note.where(id:7).find(value)
  [200,{"content-type"=>"text/plain"},[result.class.to_s]]
end
routes.draw do
  patch "/notes/:id", to: endpoint
  patch "/users/:user_id/notes/:id", to: endpoint
  patch "/notes", to: endpoint
end
request = Rack::MockRequest.new(routes)
["/notes/7","/users/7/notes/7","/notes"].each do |path|
  response = request.patch(path+"?id[]=7&user_id[]=7", input:"id[]=7&user_id[]=7", "CONTENT_TYPE"=>"application/x-www-form-urlencoded")
  p [path,response.status,response.body]
  raise unless response.status==200 && response.body==(path=="/notes" ? "Array" : "Note")
end
