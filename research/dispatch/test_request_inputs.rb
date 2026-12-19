require "action_dispatch"
require "rack/mock"
[{},{"REMOTE_ADDR"=>"127.0.0.1","HTTP_USER_AGENT"=>"test"}].each do |headers|
  request=ActionDispatch::Request.new(Rack::MockRequest.env_for("/").merge(headers))
  raise unless request.user_agent==headers["HTTP_USER_AGENT"]
  raise unless String===request.remote_ip
  p [request.user_agent,request.remote_ip]
end
# Violating the Rack header assumption defeats the proposed upper bound.
bad=ActionDispatch::Request.new(Rack::MockRequest.env_for("/").merge("HTTP_USER_AGENT"=>42))
raise unless bad.user_agent==42
