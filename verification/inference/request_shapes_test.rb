require_relative "request_shapes"
require "action_controller"

def shape(body)
  parsed = Prism.parse("def sample; #{body}; end")
  raise unless parsed.success?
  RequestShapes.derive(parsed.value.statements.body.first)&.first
end

raise unless shape("params[:x] if params[:x].is_a?(String)") == "::String?"
raise if shape("params[:x] if params[:y].is_a?(String)")
raise if shape("if params[:x].is_a?(String); params[:x]; else; 3; end")
raise if shape("params.permit(:x).to_hash.merge(x: @x)")
raise if shape("params.permit(:x).to_h.merge(x: @x) { break 0 }")
raise unless shape("params.permit(:x).to_h.merge(x: @x)") == "::ActiveSupport::HashWithIndifferentAccess"
[nil,false,3,"s",[],{}].each do |v|
  params = ActionController::Parameters.new(x: "before")
  out = params.permit(:x).to_h.merge(x: v)
  raise unless ActiveSupport::HashWithIndifferentAccess === out && out.key?("x") && out[:x] == v
end
puts "request shapes OK"
