require_relative "src/assigned"
require_relative "src/guarded"
require_relative "src/reassigned"
require_relative "src/parameters"
require_relative "src/overloads"
include Sigfactory
src=<<~'SRC'
class Tester
  def fail = nil
  def initialize(flag)
    if flag
      @x = 1
    else
      fail
    end
  end
  def value
    @x
  end
end
SRC
eval(src)
p [Assigned.variables({"test.rb"=>src},[],plain:true),Tester.new(false).value]
p Guarded.notes({"test.rb"=>src},[],[["::Tester","@x","::Integer | nil"]])
p Reassigned.scan("def f(xs);x=nil;xs.each{|v| x=v};x;end").defs
p Results.verdict(Results::Method.new("T","v",false,false,false,[],nil),[Results::Result.new(path:"f",line:1,owner:"T",name:"v",singleton:false,body:"::String",body_text:"x",returns:["nil"])],Set.new)
v = Assigned.variables({"test.rb"=>src},[],plain:true).first
raise unless v.settled? && Tester.new(false).value.nil?
raise unless Reassigned.scan("def f(xs);x=nil;xs.each{|v| x=v};x;end").defs == [1]
# Use actual Ruby formal binding and the shipped binder side by side.
total=0
%w[a a,b a=0,b a,*mid,b a,b=0,*mid,c a:,b:0 a,**kw].each do |formal|
  target=Class.new
  target.class_eval("def f(#{formal}); binding; end")
  pars=target.instance_method(:f).parameters.map { |k,n| Facts::Parameter.new(k.to_s,n.to_s) }
  (0..5).each do |n|
    [{},{a:8},{a:8,b:9}].each do |kw|
      args=(1..n).to_a
      call=Parameters::Call.new("x",1,"f","typed",nil,"self",[],args.map { |i| ["int",i.to_s] },kw.transform_keys(&:to_s).transform_values(&:to_s),nil)
      matches=Parameters.match(pars,call)
      next unless matches
      bound=target.new.f(*args,**kw)
      matches.each { |key,val| raise [key,val].inspect if val && bound.local_variable_get(key.to_sym).to_s != val }
      total+=1
    end
  end
end
p checked_bindings:total
# Run the source-only screens on each target, without booting the target.
require_relative "src/replaced"
require_relative "src/changed_reads"
require_relative "src/guards"
%w[lb wb].each do |app|
  root=ENV.fetch("DATA","/workspace/ruby-semantics/tmp")
  files=Dir.glob("#{root}/#{app}/app/**/*.rb").to_h { |f| [f,File.read(f)] }
  assigned=Assigned.variables(files,[],plain:true)
  names=files.flat_map { |f,t| Parameters.names_in(f,t) }
  reassigned=files.values.sum { Reassigned.scan(_1).defs.size }
  p app:app,assigned:assigned.size,settled_plain:assigned.count(&:settled?),dynamic:names.count { %w[dynamic public].include?(_1.how) },reassigned:reassigned
end
write=Results::Assignment.new(path:"t",line:1,owner:"::Tester",name:"@x",type:"::Integer",within:"initialize",singleton:false)
p ivar:Results.variable([write],false,v.settled?),control:Results.variable([write],false,false)
require "action_controller"
class HaltProbeController < ActionController::Base
  before_action :auth
  def render(*) = nil
  def current_user = nil
  def auth
    render "login" unless current_user
  end
  def index
    self.response_body="continued"
  end
end
node=Prism.parse('def auth; render "login" unless current_user; end').value.statements.body.first
guard=Struct.new(:callback,:test,:reader).new("auth","signed_in?","current_user")
p guard:Guards.refusal(node,guard),response:HaltProbeController.action(:index).call(Rack::MockRequest.env_for("/")).last.each.to_a
