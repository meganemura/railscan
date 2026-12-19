require "sigfactory/guards"
require "sigfactory/outline"
include Sigfactory
g=Struct.new(:reader,:test,:callback,:library).new("current_user","logged_in?","auth",false)
["def render(*) = nil",'define_method("render"){|*|nil}',"def bar = nil"].each do |decl|
  s="class C; #{decl};def auth;render 'login' unless current_user;end;end"
  w=Guards::Walk.allocate
  w.instance_variable_set(:@code,Assigned::Code.new({"t.rb"=>s}))
  w.instance_variable_set(:@refusals,{})
  p [decl,w.send(:stops?,"::C",g)]
end
["probe", "def foo; probe;end","x.instance_eval {probe}","Class.new {probe}","FactoryBot.define {probe}","example { probe }"].each do |s|
 p [s,Outline.calls(s,["probe"],bare_outside:false)]
end
