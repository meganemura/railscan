# frozen_string_literal: true
require "rack"
require "json"
raise unless Rack.release=="3.2.9"
{"origin=/next"=>String,"origin[]=a"=>Array,"origin[k]=b"=>Hash,"origin[][a]=b"=>Array}.each do |form,klass|
  env=Rack::MockRequest.env_for("/",method:"POST",input:form,"CONTENT_TYPE"=>"application/x-www-form-urlencoded")
  origin=Rack::Request.new(env).params["origin"]
  restored=JSON.parse(JSON.generate(origin))
  raise unless klass===restored
  p [form,origin.class,restored.class]
end
begin
  literal="first"
  literal << "second"
  raise "mutable"
rescue FrozenError
  p :exception_only
end
