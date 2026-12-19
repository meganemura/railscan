# frozen_string_literal: true
require "action_controller"
class NegotiationController < ActionController::Base
  def index
    result = respond_to do |format|
      format.html { render html: "ready" }
      format.json { render json: {status:"ready"} }
    end
    raise result.inspect unless String === result
    puts [request.format,result.class].inspect
  end

  def empty
    result = respond_to do |format|
      format.html
      format.json { render json: {} }
    end
    raise unless result.nil?
    head :ok
  end
end
[[:index,"text/html"],[:index,"application/json"],[:empty,"text/html"],[:index,"application/xml"]].each do |action,accept|
  env = Rack::MockRequest.env_for("/", "HTTP_ACCEPT"=>accept)
  begin
    _,_,body = NegotiationController.action(action).call(env)
    body.close if body.respond_to?(:close)
    raise if accept == "application/xml"
  rescue ActionController::UnknownFormat
    raise unless accept == "application/xml"
    puts "unregistered format raises"
  end
end
