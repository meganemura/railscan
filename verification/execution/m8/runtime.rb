require "active_record"
require "action_controller"
require "action_mailer"
require "action_dispatch/middleware/flash"
require_relative "src/definitions"
require_relative "src/facts"
require_relative "src/contracts"
require_relative "src/signatures"
include Sigfactory
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples) { |t| t.string :name }
class Sample < ActiveRecord::Base; end
Sample.create!(name:"a")
class SessionProbeController < ActionController::Base
  def ping = head(:ok)
end
SessionProbeController.action(:ping).call(Rack::MockRequest.env_for("/"))
c=Contracts.read(File.read("src/contracts.json"))
asked=Contracts.asked(c).map { _1.to_h.transform_keys(&:to_s) }
answers=Definitions.read(asked,Dir.pwd).map { Facts::Body.new(**_1) }
standing=Contracts.standing(c,answers)
p answers.map(&:state).tally
p standing.map { _1.broken.empty? }.tally
File.open("runtime.tsv","w") do |f|
  f.puts "rule\tpremises\tbroken\treasons"
  standing.each_with_index do |s,i|
    f.puts ["Contract.#{i+1}.#{s.contract.name}",s.contract.premises.size,s.broken.size,s.broken.map(&:state).tally.to_json].join("\t")
  end
end
class DisplacedController < ActionController::Base
  def render_to_body(*) = ["x"]
  private
  def _extract_redirect_to_status(*) = "302"
end
["render","redirect_to","redirect_back_or_to"].each do |selector|
  ctrl=DisplacedController.new
  ctrl.set_request! ActionDispatch::TestRequest.create
  ctrl.set_response! ActionDispatch::Response.new
  spec=c.find { |k| k.name.start_with?("actionpack/controller_") && k.name.end_with?("##{selector}") }
  bodies=Definitions.read(Contracts.asked([spec]).map { _1.to_h.transform_keys(&:to_s) },Dir.pwd)
  broken=Contracts.standing([spec],bodies.map { Facts::Body.new(**_1) }).first.broken
  member=spec.typed.first
  r=Definitions.typed([{"owner"=>member.owner,"name"=>member.name}],Dir.pwd).first
  meth=Definitions.constant(member.owner).instance_method(selector)
  params=meth.parameters.map { |k,n| Facts::Parameter.new(k.to_s,n&.to_s) }
  m=Facts::Method.new(name:selector,singleton:false,parameters:params,visibility:"public")
  writer=Signatures::Writer.allocate
  writer.instance_variable_set(:@written,{})
  writer.instance_variable_set(:@declared,Struct.new(:names) { def declared?(name) = names.include?(name) }.new(%w[String Integer]))
  answer=Facts::TypedMethod.new(**r)
  stood=Contracts.standing([spec],bodies.map { Facts::Body.new(**_1) }).first
  p [selector,writer.send(:withheld,stood,member,m,answer),writer.send(:obstruction,answer,member.type,{})]
  p [selector,broken.size,r[:state],r[:ahead],member.type,ctrl.public_send(selector,"/login").class]
end
require_relative "src/receivers"
require_relative "src/replaced"
require_relative "src/assigned"
require_relative "src/results"
require_relative "src/parameters"
source=<<~SRC
  class T
    def a
      @x=nil
      @x ||= 1
    end
  end
SRC
host=Struct.new(:defined,:after_raise).new({"a"=>Struct.new(:path,:line).new("x.rb",2)},false)
code=Assigned::Code.new({"x.rb"=>source})
raise unless Replaced.writes(code,[host])==Set[["x.rb",3,"@x"]]
host.after_raise=true
raise unless Replaced.writes(code,[host]).empty?
tree=Receivers.hierarchy(parents:{"X"=>nil,"Y"=>"X","Z"=>"Y"},modules:Set.new,mixins:{})
raise unless Receivers.descendants(tree,"X").sort==%w[Y Z]
raise if Receivers.ancestry({"X"=>"Y","Y"=>"X"},"X").last
decision=Results::Decision.new("X","a",false,nil,nil,false)
raise unless Results.forwarded(decision,["Y","a"],decision.with(type:"nil")).type=="nil"
raise if Results.forwarded(decision,["Y","a"],nil).type
target=Parameters::Method.new("::X","initialize",[Facts::Parameter.new("req","a")],["::X"],nil,[])
raise unless Parameters.called_as(target)=="new"
puts "Replaced, Receivers, forward and constructor selector controls"
