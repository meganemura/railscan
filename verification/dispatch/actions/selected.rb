require_relative "exits"
require_relative "nonlocal"
require "action_dispatch/testing/test_request"
class SelectedProbeController < ActionController::Base
  def choose
    respond_to do |format|
      format.html { return redirect_to "/local" }
      format.json { render json: {ok:true} }
    end
    nil
  end

  def fail_or_return
    respond_to do |format|
      format.html { return render plain:"ok" }
      format.json { raise ArgumentError }
    end
    123
  end
end
nodes = Prism.parse_file(__FILE__).value.statements.body.grep(Prism::ClassNode).first.body.body
nodes.each do |node|
  plan = WithFormats.new.result(node)
  observed = [:html,:json,:xml].map do |format|
    c = SelectedProbeController.new
    c.set_request! ActionDispatch::TestRequest.create
    c.request.format = format
    c.set_response! ActionDispatch::Response.new
    begin
      value = c.public_send(node.name)
      value.nil? ? "nil" : "::#{value.class}"
    rescue ActionController::UnknownFormat
      raise unless format == :xml
      :unknown
    rescue ArgumentError
      raise unless format == :json && node.name == :fail_or_return
      :raised
    end
  end
  raise observed.inspect unless observed.last == :unknown && observed.grep(String).uniq.sort.join(" | ") == plan[:type]
  modified = Prism.parse(node.slice.sub("format.json","format.xml")).value.statements.body.first
  raise if WithFormats.new.result(modified)[:type]
  puts [node.name,plan[:type],observed].inspect
end
