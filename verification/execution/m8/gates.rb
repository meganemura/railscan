require "active_record"
require "action_controller"
require_relative "test/lib/sigfactory/parameters"
require_relative "test/lib/sigfactory/reflect"
require_relative "test/lib/sigfactory/normal_exit"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probes) { |t| t.string :label }
class Probe < ActiveRecord::Base
  attr_writer :parcel
  cattr_accessor :token
  def take(x) = x
  def named(x:) = x
end
pmod = Sigfactory::Parameters
%w[send(*xs) public_send(*xs) method(n).call(1) send(...) send(n)].each do |expr|
  ns = pmod.names_in("probe.rb","class Probe; def f(...); #{expr}; end; end")
  raise expr unless ns.any? { |s| s.passes == (expr == "send(n)" ? 0 : nil) }
end
v = Probe.create!(label:"a")
raise unless v.send(*[:take,1]) == 1 && v.method(:take).call(2) == 2
puts "D0v2 5 selector shapes, 2 executions"
m = Struct.new(:name,:parameters)
c = Struct.new(:name,:arguments,:spread,:keywords,:kind,:reached).new("send",[["lvar","untyped"]],nil,{},"typed",["::Kernel#send"])
[:take,:named].each do |name|
  pars = v.method(name).parameters.map { |k,_| Struct.new(:kind).new(k.to_s) }
  raise unless pmod.missing_value?(m.new(name.to_s,pars),c)
  begin
    v.send(name)
    raise "bound"
  rescue ArgumentError
  end
end
class Adapter < Probe
  define_method(:send) { |name| name == :take ? public_send(name,3) : public_send(name,x:4) }
end
raise unless Adapter.new.send(:take) == 3 && Adapter.new.send(:named) == 4
puts "D1/D3 direct refused, custom adapters bind"
item = Object.new
raise unless v.public_send(:parcel=,item).equal?(item) && RubyVM::InstructionSequence.of(v.method(:parcel=)).nil?
reader = Sigfactory::Reflect::Namespaces.allocate
raise unless reader.send(:class_variable_writer?,Probe.method(:token=),:token=)
raise unless Probe.public_send(:token=,item).equal?(item)
def v.parcel=(value)
  false
end
raise unless v.public_send(:parcel=,item) == false
raise unless (v.parcel = item).equal?(item)
puts "W1/W3 identity, singleton displacement, assignment masking"
[Probe.new,Probe.first,v.destroy!].each { |r| raise unless r.present? == true && r.blank? == false }
def v.blank? = true
raise unless v.blank? && v.method(:blank?).owner != ActiveRecord::Core
puts "D2 three lifecycles plus override"
class Sample < ActionController::Base
  def render_to_body(*) = ["x"]
end
controller = Sample.new
controller.set_request! ActionDispatch::TestRequest.create
controller.set_response! ActionDispatch::Response.new
raise unless controller.method(:render).owner == ActionController::Instrumentation && controller.render("a") == ["x"]
puts "W2 render owner stable, result array"
# Feed the proposed selector with an isolated observation, not a fake
# claim that the end-to-end checker chose this entry.
normal=Sigfactory::NormalExit
owner=normal::OWNER
row=Struct.new(:owner,:name,:state,:ahead).new(owner,"render","defined",[])
facts=Struct.new(:typed_methods).new([row])
writer=Object.new
contracts=JSON.parse(File.read("src/contracts.json")).fetch("contracts")
render=contracts.flat_map { _1.fetch("typed") }.find { |r| r["owner"]==owner && r["name"]=="render" }
writer.define_singleton_method(:contract_type) { |_,_| render.fetch("type") }
raise unless normal.available(facts,writer)["render"]=="::String"
entry={"kind"=>"typed","receiver_type"=>"self","self_type"=>"::Sample","method_name"=>"render",
       "method_decls"=>["::#{owner}#render"],"return_type"=>"::String","keywords"=>{},
       "keyword_splats"=>[],"arguments"=>[{"type"=>"::String"}]}
raise unless normal.exact?(entry,"::Sample","render","::String")
row.ahead << "Override"
raise unless normal.available(facts,writer).empty?
puts "W2 synthetic selector accepted, ahead revocation held"
