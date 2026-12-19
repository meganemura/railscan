require_relative "format_exits"
require "action_controller"
require "action_controller/test_case"

def sites(second)
  tree = Prism.parse("def index; respond_to do |f|; f.html { render plain: 'ok' }; #{second}; end; end")
  raise unless tree.success?
  FormatExits.exits(tree.value.statements.body.first)
end
arms = sites("f.json { render json: obj }")
proof = arms.transform_values { {site:_1,complete:true,returns:["::String","::String"]} }
raise unless FormatExits.result(arms,proof) == "::String"
raise if FormatExits.result(arms,proof.except(:json))
proof[:json][:complete] = false
raise if FormatExits.result(arms,proof)
proof[:json][:complete] = true
proof[:json][:returns] << "nil"
raise if FormatExits.result(arms,proof)
raise if sites("f.json") || sites("f.json { return 1 }") || sites("f.json { head :ok }")
class SampleFormatsController < ActionController::Base
  def sample
    respond_to do |f|
      f.html { render plain: "hello" }
      f.json { render json: {ok: true} }
      f.xml
    end
  end
end
[:html,:json,:xml,:rss].each do |fmt|
  c = SampleFormatsController.new
  c.set_request! ActionController::TestRequest.create(c.class)
  c.set_response! ActionDispatch::TestResponse.new
  c.request.format = fmt
  begin
    value = c.sample
    raise fmt.to_s unless fmt == :xml ? value.nil? : fmt != :rss && String === value
    p [fmt,value.class]
  rescue ActionController::UnknownFormat
    raise unless fmt == :rss
    p [fmt,:exception]
  end
end
