require "action_controller"
require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples) { |t| t.string :label }
class Sample < ActiveRecord::Base
end
row=Sample.create!(label:"a")
request=ActionDispatch::Request.new(Rack::MockRequest.env_for("/samples/1?id[]=2"))
raise unless request.params["id"]==["2"]
request.path_parameters={id:row.id.to_s}
raise unless request.params["id"]==row.id.to_s
raise unless Sample.find(request.params["id"])==row
copy=ActionController::Parameters.new(request.params)
copy[:id]=[row.id.to_s]
raise unless Sample.find(copy[:id])==[row]
raise unless Sample.find([])==[]
puts [ActionPack::VERSION::STRING,ActiveRecord.version.to_s,"query array, scalar path, later array, empty array"].inspect
