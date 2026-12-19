require "action_controller"
require "action_dispatch/testing/test_request"
class FormatProbe < ActionController::Base
  def evaluate(mime)
    req=ActionDispatch::TestRequest.create
    req.set_header("HTTP_ACCEPT",mime)
    set_request!(req)
    set_response!(ActionDispatch::Response.new)
    visits=[]
    result=respond_to do |f|
      f.html
      f.json { visits << :json; "selected" }
      f.xml { visits << :xml; 17 }
    end
    [result,visits]
  rescue ActionController::UnknownFormat
    [:raised,visits]
  end
end
{"text/html"=>[nil,[]],"application/json"=>["selected",[:json]],
 "application/xml"=>[17,[:xml]],"image/png"=>[:raised,[]]}.each do |type,expected|
  actual=FormatProbe.new.evaluate(type)
  raise [type,actual].inspect unless actual==expected
end
class FormatProbe
  def nested(change)
    req=ActionDispatch::TestRequest.create
    req.set_header("HTTP_ACCEPT","application/json")
    set_request!(req)
    set_response!(ActionDispatch::Response.new)
    respond_to do |outer|
      outer.html { :outer }
      outer.json do
        request.format=:html if change
        response.delete_header("Content-Type") if change==:clear
        respond_to do |inner|
          inner.html { true }
          inner.json { "json" }
        end
      end
    end
  rescue ActionController::RespondToMismatchError
    :mismatch
  end
end
raise unless FormatProbe.new.nested(false)=="json"
raise unless FormatProbe.new.nested(true)==:mismatch
raise unless FormatProbe.new.nested(:clear)==true
