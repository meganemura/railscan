require_relative "exits"
require "action_controller/railtie"
require "action_dispatch/testing/test_request"
# Generated local methods only. Never evaluate external sources.
require_relative "cases"
cases = CASES
class ActionExitProbeController < ActionController::Base; end
def parse_body(src)
  parsed = Prism.parse("def sample; #{src}; end")
  raise unless parsed.success?
  parsed.value.statements.body.first
end
cases.each_with_index do |(src,type),i|
  result = Exits.new.result(parse_body(src))
  raise [src,result].inspect unless result[:type] == type
  ActionExitProbeController.class_eval("def sample; #{src}; end",__FILE__,__LINE__)
  observed = [false,true].map do |flag|
    c = ActionExitProbeController.new
    c.set_request! ActionDispatch::TestRequest.create
    c.request.set_header("HTTP_REFERER","http://test.host/from") if flag
    c.set_response! ActionDispatch::Response.new
    c.instance_variable_set(:@flag,flag)
    begin
      v = c.sample
      case v
      when nil then "nil"
      when true then "true"
      when String then "::String"
      when Integer then "::Integer"
      else raise v.inspect
      end
    rescue RuntimeError => e
      raise unless src == 'render plain: "ok"; raise if @flag' && flag && e.message.empty?
      nil
    end
  end
  raise [src,observed,type].inspect unless observed.compact.uniq.sort.join(" | ") == type
end
['return external if @flag; head :ok','items.each { return nil }; head :ok','head :ok if @flag; external',
 'render plain: "ok" and return if @flag; unknown'].each do |src|
  raise src if Exits.new.result(parse_body(src))[:type]
end
puts "#{cases.size} cases, two inputs each, four holds"
