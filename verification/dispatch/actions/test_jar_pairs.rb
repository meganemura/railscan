require "action_controller"
require "action_dispatch/middleware/cookies"
require "active_model"
req=ActionDispatch::Request.new({})
jar=ActionDispatch::Cookies::CookieJar
raise unless jar.build(req,{}).instance_of?(jar)
raise unless jar.build(req,{a:1}).instance_of?(jar)
klass=Class.new do
  include ActiveModel::AttributeAssignment
  attr_accessor :body
end
obj=klass.new
raw=ActionController::Parameters.new(body:"a",theme:"b")
begin
  obj.assign_attributes(raw)
  raise
rescue ActiveModel::ForbiddenAttributesError
end
obj.assign_attributes(raw.permit(:body))
raise unless obj.body=="a"
begin
  obj.assign_attributes(raw.permit(:theme))
  raise
rescue ActiveModel::UnknownAttributeError
end
puts "normal jar, permission rejection, matching and missing setter OK"
