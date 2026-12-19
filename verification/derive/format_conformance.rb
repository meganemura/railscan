# frozen_string_literal: true
require "action_controller"
require "action_controller/test_case"
require "json"
require File.expand_path("probe.rb",ARGV.fetch(0))

class FormatProbeController
  def note=(value)
    @note = value
    :ignored
  end
end

def probe(name,format,params={},skip:false)
  c = FormatProbeController.new
  c.instance_variable_set(:@skip,skip)
  req = ActionController::TestRequest.create(FormatProbeController)
  req.set_header("action_dispatch.request.query_parameters",params)
  req.format = format
  c.set_request!(req)
  c.set_response!(ActionDispatch::TestResponse.new)
  c.public_send(name)
end

raise unless probe(:registration,:json,skip:true).nil? && probe(:registration,:json) == "ok"
raise unless probe(:stop,:html) == true && probe(:stop,:json) == "after"
raise unless probe(:write,:html) == "raw"
raise unless probe(:missing,:html).nil?
values = [{},{"to"=>"x"},{"to"=>""},{"to"=>["x"]},{"to"=>{"id"=>"x"}}]
classes = values.map { |p| probe(:request_value,:html,p).class.name }
raise classes.inspect unless classes == %w[NilClass String String Array ActionController::Parameters]
raise unless values.all? { |p| probe(:request_value,:json,p) == "ok" }
puts JSON.generate({html:classes,json:"String",writer:"Symbol",assigned:"String"})
