require "action_controller"
require "tempfile"
Tempfile.create do |f|
  upload=ActionDispatch::Http::UploadedFile.new(tempfile:f)
  values=[nil,true,false,1.1,upload,1,[], "x",{}, {key:1}, {key:{x:3}}, {key:[1]}]
  result=values.map do |v|
    ActionController::Parameters.new(a:v)[:a][:key].class
  rescue NoMethodError,TypeError => e
    e.class
  end
  p result
  raise unless result==[NoMethodError]*5+[TypeError]*3+[NilClass,Integer,ActionController::Parameters,Array]
end
class Wrapper
  def [](key) = Date.today
end
raise unless ActionController::Parameters.new(a:Wrapper.new)[:a][:key].is_a?(Date)
params=ActionController::Parameters.new(user:{name:"A"})
raise unless params[:user][:name]=="A"
params[:user]=[]
begin
  params[:user][:password]
  raise "replacement not detected"
rescue TypeError
end
