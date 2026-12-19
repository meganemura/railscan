require "steep"
require "action_controller"
require_relative "main/lib/sigfactory/scarp_project"
include Sigfactory
def parsed(text)
  Steep::Source.new_parser.parse(Parser::Source::Buffer.new("e.rb",1,source:text))
end
class ArmsController < ActionController::Base
  define_method("fail") { 7 }
end
["fail", 'missing&.name = "s"'].each do |expr|
  text=%Q{respond_to { |f| f.html { #{expr} }; f.json { "ok" } }}
  ty=FormatArms.type(parsed(text),->(_) { ["untyped",[FormatArms::MIME_RESPONDS]] },Assigned::Code.defined_names(Prism.parse(%q{define_method("fail") { 7 }}).value))
  ArmsController.class_eval("def missing = nil")
  ArmsController.class_eval("def probe; #{text}; end")
  c=ArmsController.new
  c.set_request! ActionDispatch::TestRequest.create
  c.set_response! ActionDispatch::Response.new
  c.request.format=:html
  p [expr,ty,c.probe]
end
[true,false].product([true,false]).each do |a,b|
  v=ScarpProject.exact({"chosen_by_untyped"=>a,"untyped_branch"=>b},"nil")
  raise unless v==((a || b) ? "untyped" : "nil")
end
proj=Project.allocate
p [proj.send(:writes_local?,parsed("set(x = 1)")),proj.send(:writes_local?,parsed("1"))]
typing=Object.new
def typing.type_of(node:) = node.type==:int ? "untyped" : "nil"
raise unless proj.send(:value_type,parsed("if true then 1 else nil end"),typing,{})=="untyped"
