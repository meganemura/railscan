require "action_controller"
require "action_controller/test_case"
class ProbeController < ActionController::Base
  def bare
    respond_to do |format|
      format.html
      format.json
    end
  end
  def handled
    respond_to{|format|format.html{ :done }}
  end
end
def run(method,format,variant)
  c=ProbeController.new
  req=ActionController::TestRequest.create(ProbeController)
  req.format=format
  req.variant=variant if variant
  c.set_request!(req)
  c.set_response!(ActionDispatch::TestResponse.new)
  c.public_send(method)
rescue ActionController::UnknownFormat
  :unknown
end
results=[:html,:json,:xml].product([nil,:phone]).map{|f,v|run(:bare,f,v)}
p results
raise unless results==[nil,nil,nil,nil,:unknown,:unknown] && run(:handled,:html,nil)==:done
class ProbeController
  def mixed
    respond_to do |format|
      format.html { redirect_to "/test" }
      format.json { head :no_content }
    end
  end
  def payload
    respond_to{|format|format.json {render json: {ok:true}}}
  end
end
mixed=[run(:mixed,:html,nil),run(:mixed,:json,nil),run(:payload,:json,nil)]
p mixed
raise unless mixed==[302,true,'{"ok":true}']
