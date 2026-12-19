# frozen_string_literal: true
require "action_controller"
require "json"

class RenderProbeController < ActionController::Base
  def index
    option = params.fetch(:kind).to_sym
    input = params[:value]
    output = render option => input
    raise output.class.to_s unless String === output
    puts JSON.generate(option:,input:input.class.name,output:output.class.name)
  end
end

%w[plain html body json].product(["value=a","value[]=first&value[]=second","value[key]=v",""]).each do |kind,query|
  env = Rack::MockRequest.env_for("/?kind=#{kind}&#{query}")
  _,_,body = RenderProbeController.action(:index).call(env)
  body.close if body.respond_to?(:close)
end

class EscapeProbeController < ActionController::Base
  def index
    if params[:location]
      dest = [1].each { break "/ready" }
      result = redirect_to dest
      raise result.inspect unless result == 302
    else
      value = [1].each { break :ok }
      result = head value
      raise result.inspect unless result == true
    end
  end
end
["/","/?location=1"].each do |path|
  status,_,body = EscapeProbeController.action(:index).call(Rack::MockRequest.env_for(path))
  raise unless status == (path == "/" ? 200 : 302)
  body.close if body.respond_to?(:close)
end

class MixedProbeController < ActionController::Base
  def index
    value = [1].each { return :cancel if params[:exit]; break :ok }
    head value
  end
end
["/","/?exit=1"].each do |path|
  controller = MixedProbeController.new
  controller.set_request!(ActionDispatch::Request.new(Rack::MockRequest.env_for(path)))
  controller.set_response!(ActionDispatch::Response.new)
  raise unless controller.index == (path == "/" ? true : :cancel)
end
