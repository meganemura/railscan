# frozen_string_literal: true
require_relative "record_rest"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:rest_probes)
class RestProbe < ActiveRecord::Base
  def reorder(index, others: []) = [index,others]
end
src = <<~SOURCE
  def records
    RestProbe.all.find(Array(@ids))
  end
  def dispatch
    first,*rest = records
    first.reorder(index, others: rest)
  end
SOURCE
klass = Class.new { attr_accessor :ids; def index = 1 }
klass.class_eval(src)
fn,caller_fn = Prism.parse(src).value.statements.body
fact = {boot:"test",source:Digest::SHA256.hexdigest(fn.slice),model:"RestProbe",hold:[],
  dependencies:["relation"],targets:["Kernel#Array","ActiveRecord::FinderMethods#find"]}
proof = RecordRest.find(fn,RestProbe,"test",fact)
read = caller_fn.body.body.first.value.location
edge = {boot:"test",hold:[],caller:Digest::SHA256.hexdigest(caller_fn.slice),target:[:records,proof[:source]],
  range:[read.start_offset,read.end_offset]}
split = RecordRest.split(caller_fn,proof,edge)
raise unless split[:head] == "::RestProbe?" && split[:rest] == "::Array[::RestProbe]"
raise if RecordRest.split(caller_fn,proof,edge.merge(hold:["unknown"]))
raise if RecordRest.find(fn,RestProbe,"test",fact.merge(targets:[]))
obj = klass.new
a,b = RestProbe.create!,RestProbe.create!
obj.ids = a.id
raise unless obj.dispatch == [1,[]]
obj.ids = [a.id,b.id]
raise unless obj.dispatch == [1,[b]]
obj.ids = []
raise unless obj.records == []
begin
  obj.dispatch
  abort
rescue NoMethodError => e
  raise unless e.receiver.nil? && e.name == :reorder
end
puts [proof[:type],split[:head],split[:rest]].inspect
conn = ActiveRecord::Base.connection
conn.create_table(:owner_probes)
conn.add_column(:rest_probes,:owner_probe_id,:integer)
RestProbe.reset_column_information
class OwnerProbe < ActiveRecord::Base
  has_many :rest_probes, inverse_of: :owner_probe
  has_many :regular_probes, class_name:"RestProbe"
end
RestProbe.belongs_to :owner_probe
owner = OwnerProbe.create!
saved = owner.rest_probes.create!
owner.rest_probes.load
raise unless owner.rest_probes.find([-1]) == [nil]
[:regular_probes,:rest_probes].each do |association|
  code = "def records = @owner.#{association}.find(Array(@ids))"
  fn = Prism.parse(code).value.statements.body.first
  row = fact.merge(source:Digest::SHA256.hexdigest(fn.slice),association_owner:OwnerProbe,
    targets:["Kernel#Array","ActiveRecord::Associations::CollectionProxy#find"])
  evidence = RecordRest.find(fn,RestProbe,"test",row)
  puts evidence[:type]
  raise unless evidence[:nullable] == (association == :rest_probes)
  klass.class_eval(code)
  obj.instance_variable_set(:@owner,owner)
  obj.ids = [saved.id]
  raise unless obj.records == [saved]
  obj.ids = [-1]
  if association == :regular_probes
    begin
      obj.records
      abort
    rescue ActiveRecord::RecordNotFound
    end
  else
    raise unless obj.records == [nil]
  end
end
require_relative "omitted_array"
target = Prism.parse("def reorder(index, others: []) = [index,others]").value.statements.body.first
check = lambda do |code|
  call = Prism.parse(code).value.statements.body.first
  hit = {boot:"test",target:[target.name,Digest::SHA256.hexdigest(target.slice)],hold:[],
    source:Digest::SHA256.hexdigest(code),range:[call.location.start_offset,call.location.end_offset]}
  OmittedArray.derive(call,target,"test",hit)
end
raise unless check.call("record.reorder index")[:length] == 0
raise if check.call("record.reorder(index, others: nil)") || check.call("record.reorder(index, **opts)")
raise unless saved.reorder(2).last.empty? && saved.reorder(2,others:nil).last.nil?
raise if saved.reorder(2).last.equal?(saved.reorder(2).last)
