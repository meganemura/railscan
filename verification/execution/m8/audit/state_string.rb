require_relative "main/lib/sigfactory/changed_reads"
require_relative "main/lib/sigfactory/guarded"
require "active_record"
include Sigfactory
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:examples){ |t| t.string :name }
class Example < ActiveRecord::Base; end
["x.name = nil", "y.name = nil","x.reload"].each do |operation|
  text=<<~SRC
    def probe(x)
      y=x
      return unless x.name
      #{operation}
      x.name.length
    end
  SRC
  calls=[3,5].map { |i| Parameters::Call.new("x.rb",i,"name","typed","x","::Example",["::Example#name"],[],{},nil) }
  calls << Parameters::Call.new("x.rb",5,"length","typed","x.name","::String",["::String#length"],[],{},nil)
  answer=ChangedReads.of({"x.rb"=>text},calls,Set["::Example#name"],Set.new)
  eval(text)
  x=Example.create!(name:(operation=="x.reload" ? nil : "x"))
  x.name="x"
  actual=begin;probe(x);rescue NoMethodError=>e;e.name;end
  p [operation,answer,actual]
end
text=<<~SRC
  class G
    define_method("fail") { nil }
    def get
      return @x if @x
      fail
      @x
    end
  end
SRC
p Guarded.notes({"x.rb"=>text},[],[["::G","@x","::Integer | nil"]])
require_relative "main/lib/sigfactory/view_variables"
require "action_controller"
require "tmpdir"
source=<<~SRC
  class HaltViewController < ActionController::Base
    define_method("head") { |*| nil }
    def index
      return head(:ok) if params[:skip]
      @x=1
    end
  end
SRC
eval(source)
code=Assigned::Code.new({"a.rb"=>source})
owner="::HaltViewController"
ctrl=Struct.new(:name,:callbacks).new(owner,[])
d=ViewVariables::Decision.allocate
d.instance_variable_set(:@code,code)
d.instance_variable_set(:@facts,Struct.new(:controllers).new([]))
found=code.find(owner,:index).last
v=d.send(:written_at,ctrl,"index",found,[],true,"@x")
Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/halt_view")
  File.write("#{dir}/halt_view/index.html.erb","<%= @x.inspect %>")
  HaltViewController.prepend_view_path(dir)
  p [:implicit,v,HaltViewController.action(:index).call(Rack::MockRequest.env_for("/?skip=1")).last.each.to_a]
end
class ExampleHolder
  attr_reader :record
  def initialize(record) = @record=record
  delegate :name, to: :@record, allow_nil: true
end
var=Results::Variable.new("::ExampleHolder","@record","::Example | nil",nil)
vars={["::ExampleHolder","@record"]=>var}
ask=Results::Decision.new("::ExampleHolder","name",false,nil,nil,false)
via=Results::Delegation.new(ask.owner,ask.name,"name","@record",true)
raise unless Results.reader(ask,"@record",vars)==[var.type,nil]
decided=Results.delegated(ask,via,{},vars,Set.new,{["::Example","name"]=>"::String | nil"})
raise unless decided.type=="::String | nil"
raise unless [nil,Example.new(name:"s")].map { ExampleHolder.new(_1).name }==[nil,"s"]
puts "delegate and attribute reader nullable"
require_relative "main/lib/sigfactory/signatures"
module Sharing
  extend ActiveSupport::Concern
  class_methods do
    def own = self
  end
end
class East < Example; include Sharing; end
class West < Example; include Sharing; end
members=[West,East].map { |k| Struct.new(:name,:kind,:extends).new(k.name,"class",["Sharing::ClassMethods"]) }
writer=Signatures::Writer.allocate
facts=Struct.new(:namespaces,:patches).new(members,[])
writer.instance_variable_set(:@facts,facts)
raise unless writer.extenders("Sharing::ClassMethods")==[East.own.name,West.own.name]
facts.patches << members.first
raise if writer.extenders("Sharing::ClassMethods")
puts "class methods: two hosts, patch revoked"
