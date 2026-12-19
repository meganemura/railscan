require "action_dispatch/testing/test_request"
class QueryExitProbeController < ActionController::Base
  class Recipient
    def destination=(_input); :ignored; end
  end
  def choose
    @entry = Recipient.new
    respond_to do |format|
      format.html do
        if params[:to]
          @title = "Send"
          @entry.destination = params[:to]
        end
      end
      format.json { render json: {ok:true} }
    end
  end
end

def outcome(query,format)
  c = QueryExitProbeController.new
  c.set_request! ActionDispatch::TestRequest.create("QUERY_STRING"=>query)
  c.request.format = format
  c.set_response! ActionDispatch::Response.new
  c.choose
end
expected = [nil,"abc","",["abc"],ActionController::Parameters]
["","to=abc","to=","to%5B%5D=abc","to%5Bx%5D=abc"].zip(expected).each do |query,want|
  got = outcome(query,:html)
  raise got.inspect unless want === got
  raise unless outcome(query,:json).is_a?(String)
  puts [query,got.class.name].inspect
end
