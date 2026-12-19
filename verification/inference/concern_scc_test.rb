# frozen_string_literal: true
require_relative "concern_scc"
require_relative "concern_chain"
class TargetScc < ActiveRecord::Base; end
module MixScc; end
src = <<~SOURCE
  def left
    return target_scc if @ready
    right
  end
  def right
    return self if @local
    left
  end
  def outward = left
  def empty_a = empty_b
  def empty_b = empty_a
  def external
    return target_scc if @ready
    unknown_input
  end
  def from_external = external
SOURCE
MixScc.module_eval(src)
class RootScc < ActiveRecord::Base
  include MixScc
  belongs_to :target_scc
end
class ChildScc < RootScc; end
hosts = [RootScc,ChildScc]
facts = {boot:"synthetic",closed:true,unnamed:0}
nodes = Prism.parse(src).value.statements.body
raise unless ConcernChain.solve(MixScc,nodes,hosts,**facts).empty?
run = ->(**flags) { ConcernScc.solve(MixScc,nodes,hosts,**facts.merge(flags)) }
result = run.call
raise unless result[:rbs].keys == [:left,:right,:outward]
raise unless result[:rbs].values.all? { _1.end_with?("(::ChildScc | ::RootScc | ::TargetScc | nil)") }
raise unless run.call(unnamed:1)[:rbs].empty? && run.call(closed:false)[:rbs].empty?
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
conn = ActiveRecord::Base.connection
conn.create_table(:target_sccs)
conn.create_table(:root_sccs) { |t| t.references :target_scc }
hosts.each do |host|
  obj = host.new
  obj.instance_variable_set(:@local,true)
  raise unless obj.outward.equal?(obj)
  obj.instance_variable_set(:@ready,true)
  raise unless obj.outward.nil?
  target = TargetScc.new
  obj.target_scc = target
  raise unless obj.outward.equal?(target)
  raise unless result[:answers][[host.name,:empty_a]].gaps.first.first == :ungrounded
  raise unless result[:answers][[host.name,:from_external]].gaps.first.first == :unknown
end
ChildScc.define_method(:right) { 1 }
raise unless run.call[:rbs].empty?
puts result[:rbs].values

module SourceScc
  def status_value = true
end
RootScc.include(SourceScc)
module FlagScc; end
flags = <<~SOURCE
  def primary_flag
    return status_value if @loaded
    alternate_flag
  end
  def alternate_flag = primary_flag
  def visible_flag = alternate_flag
SOURCE
FlagScc.module_eval(flags)
entries = Prism.parse(flags).value.statements.body
RootScc.include(FlagScc)
inputs = hosts.map do |h|
  {host:h.name,name: :status_value,owner:"SourceScc",boot:"synthetic",type:"bool",arity:0,
    location:SourceScc.instance_method(:status_value).source_location,hold:[],dependencies:["synthetic:status_value"]}
end
derive = ->(contracts) { ConcernScc.solve(FlagScc,entries,hosts,contracts:,**facts)[:rbs] }
require_relative "concern_rows"
row = ["::SourceScc","instance","status_value","bool"]
import = lambda do |rows,boot="synthetic",bindings=inputs|
  bytes = JSON.generate(rows)
  manifest = {boot:"synthetic",sha:Digest::SHA256.hexdigest(bytes),
    bindings:bindings.map { _1.merge(row:) }}
  ConcernRows.import(bytes,hosts,boot,manifest)
end
raise unless derive.call(import.call([row])) == derive.call(inputs)
raise unless import.call([row,row]).empty? && import.call([row],"old").empty?
raise unless derive.call(import.call([row],"synthetic",inputs.drop(1))).empty?
raise unless import.call([row.dup.tap { _1[1] = "singleton" }]).empty?
raise unless derive.call([]).empty? && derive.call(inputs).values.grep(/\(bool\)/).size == 3
raise unless derive.call(inputs.drop(1)).empty? && derive.call(inputs+inputs).empty?
[{type:"untyped"},{hold:["open"]},{boot:"old"},{location:nil},{dependencies:[]}].each do |delta|
  raise unless derive.call([inputs.first.merge(delta),inputs.last]).empty?
end
hosts.each do |host|
  obj = host.new
  obj.instance_variable_set(:@loaded,true)
  raise unless obj.visible_flag == true
end
ChildScc.define_method(:status_value) { nil }
raise unless derive.call(inputs).empty?

module ExitScc; end
exit_src = <<~SOURCE
  def verify
    touch_log
    raise ArgumentError if @invalid
  end
  def checked = verify
  def optional
    touch_log
    return unless @ready
    status_value
  end
  def forwarded = optional
  def risky
    return unknown_input if @ready
    status_value
  end
  def nested
    [1].each { return 1 }
    status_value
  end
SOURCE
ExitScc.module_eval(exit_src)
RootScc.include(ExitScc)
RootScc.define_method(:touch_log) { :logged }
methods = Prism.parse(exit_src).value.statements.body
guard = methods.first
site = guard.breadth_first_search { |n| Prism::CallNode === n && n.name == :raise }
fact = {boot:"synthetic",owners:["Kernel"],hold:[],sha:Digest::SHA256.hexdigest(guard.slice)}
solve_exit = lambda do |raise_fact,contracts|
  ConcernScc.solve(ExitScc,methods,[RootScc],**facts,contracts:,
    raises:{["RootScc",:verify]=>{site.location.start_offset=>raise_fact}})[:rbs]
end
results = solve_exit.call(fact,inputs.take(1))
raise unless results.keys == [:verify,:checked,:optional,:forwarded,:nested]
raise unless results[:checked].end_with?("(nil)") && results[:forwarded].end_with?("(bool | nil)")
raise unless solve_exit.call(fact,[]).keys == [:verify,:checked]
raise unless solve_exit.call(fact.merge(hold:["ambiguous"]),inputs.take(1)).keys == [:optional,:forwarded,:nested]
obj = RootScc.new
raise unless obj.checked.nil? && obj.forwarded.nil?
obj.instance_variable_set(:@ready,true)
raise unless obj.forwarded == true && obj.nested == 1
puts results.values
RootScc.define_method(:raise) { |*| 1 }
raise unless solve_exit.call(fact,inputs.take(1)).keys == [:optional,:forwarded,:nested]
raise unless results.fetch(:nested).end_with?("(::Integer | bool)")
module IterScc; end
iter = <<~SOURCE
  def choose
    @items.each { |item| return "found" if item }
    nil
  end
  def locate = choose
  def leak
    @items.each { |item| return item }
    nil
  end
  def rebound
    Object.new.instance_exec { return self }
    nil
  end
  def deferred
    callback = -> { return 1 }
    nil
  end
SOURCE
IterScc.module_eval(iter)
RootScc.include(IterScc)
iteration = ConcernScc.solve(IterScc,Prism.parse(iter).value.statements.body,[RootScc],**facts)
raise unless iteration[:rbs].keys == [:choose,:locate]
raise unless iteration[:rbs][:locate].end_with?("(::String | nil)")
obj.instance_variable_set(:@items,[])
raise unless obj.locate.nil?
obj.instance_variable_set(:@items,[1])
raise unless obj.locate == "found" && obj.leak == 1 && obj.deferred.nil?
puts iteration[:rbs].values
raise if obj.rebound.equal?(obj)
module CollectionScc; end
RootScc.has_many :target_sccs
collection = <<~SOURCE
  def chosen
    target_sccs.each { |record| return record if record }
    nil
  end
  def selected = chosen
  def reassigned
    target_sccs.each { |record| record = 1; return record if record }
    nil
  end
SOURCE
CollectionScc.module_eval(collection)
RootScc.include(CollectionScc)
collect = lambda do
  ConcernScc.solve(CollectionScc,Prism.parse(collection).value.statements.body,[RootScc],**facts)
end
matches = collect.call
raise unless matches[:rbs].keys == [:chosen,:selected] && matches[:rbs][:selected].end_with?("(::TargetScc | nil)")
obj = RootScc.new
raise unless obj.selected.nil?
obj.target_sccs << TargetScc.new
raise unless TargetScc === obj.selected && obj.reassigned == 1
module FilterScc; end
filter = <<~SOURCE
  def visible
    target_sccs.each { |record| return record if record.active? }
    nil
  end
  def label
    target_sccs.each { |record| return record.label if record.active? }
    nil
  end
  def title = label
  def unknown_label
    target_sccs.each { |record| return record.external if record.active? }
    nil
  end
SOURCE
FilterScc.module_eval(filter)
RootScc.include(FilterScc)
class TargetScc
  attr_accessor :active
  def active? = !!active
  def label = "example"
end
contracts = {active?:"bool",label:"::String"}.map do |name,type|
  {host:"TargetScc",owner:"TargetScc",boot:"synthetic",name:,type:,arity:0,
    location:TargetScc.instance_method(name).source_location,hold:[],dependencies:["synthetic:#{name}"]}
end
apply = lambda do |bindings|
  ConcernScc.solve(FilterScc,Prism.parse(filter).value.statements.body,[RootScc],**facts,contracts:bindings)
end
out = apply.call(contracts)
raise unless out[:rbs].keys == [:visible,:label,:title] && out[:rbs][:title].end_with?("(::String | nil)")
raise unless out[:proof][["RootScc",:label]][:edges].first[:predicate][:contract][:type] == "bool"
raise unless apply.call([])[:rbs].keys == [:visible]
raise unless obj.visible.nil? && obj.title.nil?
active = TargetScc.new
active.active = true
obj.target_sccs << active
raise unless obj.visible.equal?(active) && obj.title == "example"
require_relative "collection_sites"
sites = lambda do |result|
  CollectionSites.extract(result,filter,"filter.rb",Prism.parse(filter).value.statements.body)
end
rows = sites.call(out)
["# moved\n"+filter,filter+"# changed\n"].each do |modified|
  raise unless CollectionSites.extract(out,modified,"filter.rb",Prism.parse(modified).value.statements.body).empty?
end
raise unless rows.map { _1[:role] }.tally == {argument:3,predicate:3,projection:1}
raise unless rows.select { _1[:role] == :predicate }.all? { _1[:expression] == "record.active?" }
raise unless out[:answers].fetch(["RootScc",:unknown_label]).gaps.first.first == :projection
raise unless sites.call(apply.call([])).map { _1[:role] } == [:argument]*3
puts rows.map { _1[:role] }.tally.inspect
class SpecialTargetScc < TargetScc
  def label = 999
end
raise unless apply.call(contracts)[:rbs].keys == [:visible]
SpecialTargetScc.remove_method(:label)
raise unless apply.call(contracts)[:rbs] == out[:rbs]
TargetScc.define_method(:label) { 123 }
raise unless obj.title == 123 && apply.call(contracts)[:rbs].keys == [:visible]
puts out[:rbs].values
RootScc.define_method(:target_sccs) { [1] }
raise unless collect.call[:rbs].empty?
puts matches[:rbs].values

RootScc.remove_method(:raise)
module ShapeScc; end
shapes = <<~SOURCE
  def check_status(code: nil)
    return if code
    raise ArgumentError if @invalid
  end
  def label_for(user, count = 1, mode:, prefix: nil)
    return if user.nil?
    "ok"
  end
  def valid = label_for(self, mode: :read)
  def checked_status = check_status(code: 1)
  def invalid = label_for(self)
  def extra = check_status(1)
  def raw(user) = user
SOURCE
ShapeScc.module_eval(shapes)
ChildScc.include(ShapeScc)
nodes = Prism.parse(shapes).value.statements.body
fn = nodes.first
pos = fn.breadth_first_search { |n| Prism::CallNode === n && n.name == :raise }.location.start_offset
raise_row = fact.merge(sha:Digest::SHA256.hexdigest(fn.slice))
shape_out = ConcernScc.solve(ShapeScc,nodes,[ChildScc],**facts,raises:{["ChildScc",:check_status]=>{pos=>raise_row}})
puts shape_out[:rbs].values
raise unless shape_out[:rbs].keys == [:check_status,:label_for,:valid,:checked_status,:raw]
raise unless shape_out[:rbs][:label_for] == "def label_for: (untyped, ?untyped, mode: untyped, ?prefix: untyped) -> (::String | nil)"
obj = ChildScc.new
raise unless obj.valid == "ok" && obj.checked_status.nil? && obj.label_for(nil,mode: :read).nil?
module EchoScc; end
echo = <<~SOURCE
  def as_text = echo("x")
  def as_number = echo(2)
  def as_missing = echo(nil)
  def opaque(arg) = echo(arg)
  def echo(arg) = arg
SOURCE
EchoScc.module_eval(echo)
RootScc.include(EchoScc)
run_echo = -> { ConcernScc.solve(EchoScc,Prism.parse(echo).value.statements.body,hosts,**facts)[:rbs] }
expected = run_echo.call
raise unless expected.values == ["def as_text: () -> (::String)","def as_number: () -> (::Integer)",
  "def as_missing: () -> (nil)","def opaque: [Input] (Input) -> Input","def echo: [Input] (Input) -> Input"]
puts expected.values
hosts.each do |host|
  instance = host.new
  raise unless instance.as_text == "x" && instance.as_number == 2 && instance.as_missing.nil?
end
forward = <<~SOURCE
  def concrete = chain(5)
  def chain(value) = opaque(value)
  def loop_one(value) = loop_two(value)
  def loop_two(value) = loop_one(value)
SOURCE
EchoScc.module_eval(forward)
forwarded = lambda do
  ConcernScc.solve(EchoScc,Prism.parse(forward+echo).value.statements.body,hosts,**facts)[:rbs]
end
raise unless forwarded.call.keys == [:concrete,:chain,*expected.keys]
raise unless forwarded.call[:concrete] == "def concrete: () -> (::Integer)"
token = Object.new
raise unless ChildScc.new.chain(token).equal?(token)
ChildScc.define_method(:echo) { |_| false }
raise unless run_echo.call.empty?
raise unless forwarded.call.empty?

module ProjectScc; end
project = <<~SOURCE
  def project(source, mode:, value: nil) = value
  def second(first, next_value) = next_value
  def selected = project(self, value: "yes", mode: 1)
  def absent = project(self, mode: 2)
  def selected_number = second("ignored",3)
  def missing = project(1, value: "no")
  def dynamic(key) = project(self, mode: 2, value: key)
SOURCE
ProjectScc.module_eval(project)
RootScc.include(ProjectScc)
results = ConcernScc.solve(ProjectScc,Prism.parse(project).value.statements.body,hosts,**facts)[:rbs]
puts results.values
raise unless results.keys == [:project,:second,:selected,:absent,:selected_number,:dynamic]
raise unless results[:selected].end_with?("(::String)") && results[:absent].end_with?("(nil)") && results[:selected_number].end_with?("(::Integer)")
obj = ChildScc.new
raise unless obj.selected == "yes" && obj.absent.nil? && obj.selected_number == 3
raise unless results[:dynamic] == "def dynamic: [Input] (Input) -> Input"
more = <<~SOURCE
  def top = dynamic(3)
  def changed(key) = project(self, mode: (key = 2), value: key)
SOURCE
ProjectScc.module_eval(more)
combined = ConcernScc.solve(ProjectScc,Prism.parse(more+project).value.statements.body,hosts,**facts)
raise unless combined[:rbs][:top] == "def top: () -> (::Integer)" && !combined[:rbs][:changed]
raise unless obj.top == 3 && obj.changed("bad") == 2
module ChoiceScc; end
choice = <<~SOURCE
  def pick(flag, first, second:) = flag ? first : second
  def left_value = pick(0, "a", second: 2)
  def right_value = pick(nil, "a", second: 2)
  def both(flag) = pick(flag, "a", second: 2)
  def uncertain(flag, data) = pick(flag, data, second: 2)
  def fixed(data) = pick(false, data, second: 2)
SOURCE
ChoiceScc.module_eval(choice)
RootScc.include(ChoiceScc)
output = ConcernScc.solve(ChoiceScc,Prism.parse(choice).value.statements.body,hosts,**facts)[:rbs]
puts output.values
raise unless output.keys == [:pick,:left_value,:right_value,:both,:uncertain,:fixed]
raise unless output[:both].end_with?("(::Integer | ::String)") && output[:fixed].end_with?("(::Integer)")
raise unless obj.left_value == "a" && obj.right_value == 2 && obj.both("") == "a" && obj.both(false) == 2
raise unless obj.uncertain(true,:unseen) == :unseen && obj.fixed(:unseen) == 2
raise unless output[:uncertain] == "def uncertain: [Input] (untyped, Input) -> (Input | ::Integer)"
more_choice = <<~SOURCE
  def indirect(flag) = uncertain(flag, "known")
  def danger(flag, data) = pick(flag, (data = false), second: 2)
SOURCE
ChoiceScc.module_eval(more_choice)
joined = ConcernScc.solve(ChoiceScc,Prism.parse(more_choice+choice).value.statements.body,hosts,**facts)[:rbs]
raise unless joined[:indirect].end_with?("(::Integer | ::String)") && !joined[:danger]
raise unless obj.indirect(true) == "known" && obj.indirect(false) == 2 && obj.danger(true,"x") == false
