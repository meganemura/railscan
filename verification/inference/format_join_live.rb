# frozen_string_literal: true
require "action_controller"
class MixedController < ActionController::Base
  def index
    result = select_response
    puts [params[:go],request.format.to_s,result.class].inspect
    raise unless result.class.name == (params[:go] ? "NilClass" : request.format.html? ? "Integer" : "String")
  end
  private
  def select_response
    if params[:go]
      head :ok
      return
    end
    respond_to do |format|
      format.html { redirect_back_or_to "/other" }
      format.json { render json: {ok:true} }
    end
  end
end
["text/html","application/json"].product(["","?go=1"]).each do |accept,suffix|
  _,_,body = MixedController.action(:index).call(Rack::MockRequest.env_for("/"+suffix,"HTTP_ACCEPT"=>accept))
  body.close if body.respond_to?(:close)
end
