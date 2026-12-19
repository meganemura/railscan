# frozen_string_literal: true
require_relative "pluck_prefix"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:rank_probes) { |t| t.float :score,null:false }
class RankProbe < ActiveRecord::Base; end
src = <<~SOURCE
  def neighbors(scope)
    a,b = scope.limit(2).pluck(:score)
    a ||= RankProbe.maximum(:score)
    b ||= a + 1
    [a,b]
  end
SOURCE
klass = Class.new
klass.class_eval(src)
fn = Prism.parse(src).value.statements.body.first
sites = {}
[:pluck,:nullable_number].each_with_index do |role,i|
  expr = fn.body.body[i].value
  sites[expr.location.start_offset] = {role:,boot:"fixture",source:Digest::SHA256.hexdigest(fn.slice),
    end:expr.location.end_offset,hold:[],dependencies:["RankProbe.score"],type:"::Float",nonnull:!RankProbe.columns_hash["score"].null}
end
run = -> { PluckPrefix.solve(fn,"fixture",sites) }
result = run.call
raise unless result[:type] == "[::Float, ::Float]" && result[:failures].one?
obj = klass.new
begin
  obj.neighbors(RankProbe.all)
  abort
rescue NoMethodError => e
  raise unless e.receiver.nil? && e.name == :+
end
RankProbe.create!(score:1.5)
raise unless obj.neighbors(RankProbe.none) == [1.5,2.5] && obj.neighbors(RankProbe.all) == [1.5,2.5]
RankProbe.create!(score:4.5)
raise unless obj.neighbors(RankProbe.order(:score)) == [1.5,4.5]
sites.values.first[:nonnull] = false
raise if run.call
puts result[:type]
raise unless result[:sites].values.first[:nonnull]
require_relative "tuple_gap"
source = src.sub("a + 1","a + (items.count.succ * 2)").sub("neighbors(scope)","neighbors(scope, items)")
consumer = "def gap(scope, items); low,high = neighbors(scope, items); high - low; end"
klass.class_eval(source)
klass.class_eval(consumer)
producer,caller_fn = [source,consumer].map { Prism.parse(_1).value.statements.body.first }
sha = Digest::SHA256.hexdigest(producer.slice)
facts = {}
[:pluck,:nullable_number,:step].each_with_index do |role,i|
  expr = producer.body.body[i].value
  expr = expr.arguments.arguments.first if i == 2
  facts[expr.location.start_offset] = {role:,boot:"test",source:sha,end:expr.location.end_offset,
    type:i == 2 ? "::Integer" : "::Float",dependencies:[role],nonnull:true,hold:[]}
end
pos = caller_fn.body.body.first.value.location
edge = {boot:"test",hold:[],target:[:neighbors,sha],caller:Digest::SHA256.hexdigest(caller_fn.slice),range:[pos.start_offset,pos.end_offset]}
derive = ->(hit) { TupleGap.derive(caller_fn,producer,PluckPrefix.solve(producer,"test",facts),hit) }
raise unless derive.call(edge)[:type] == "::Float"
raise unless obj.gap(RankProbe.none,[1,2]) == 6.0 && obj.gap(RankProbe.order(:score),[]) == 3.0
raise if derive.call(edge.merge(hold:["unknown"])) || derive.call(edge.merge(boot:"stale"))
facts.values.last[:hold] = ["unknown"]
raise if derive.call(edge)
puts "gap ::Float"

branch_src = <<~SOURCE
  def neighbors(scope, items)
    relation = scope.limit(2)
    if items.empty?
      b = scope.minimum(:score) || (2 * 1)
      a = b - 1
    else
      a,b = relation.pluck(:score)
      a ||= RankProbe.maximum(:score)
      b ||= a + (items.count.succ * 2)
    end
    [a,b]
  end
SOURCE
klass.class_eval(branch_src)
producer = Prism.parse(branch_src).value.statements.body.first
sha = Digest::SHA256.hexdigest(producer.slice)
edge[:target] = [:neighbors,sha]
branch = producer.body.body[1]
minimum = branch.statements.body.first.value.left
pluck,maximum,step = branch.subsequent.statements.body.map(&:value)
facts = {}
[minimum,pluck,maximum,step.arguments.arguments.first].zip([:nullable_number,:pluck,:nullable_number,:step]).each do |node,role|
  facts[node.location.start_offset] = {role:,boot:"test",source:sha,end:node.location.end_offset,
    type:role == :step ? "::Integer" : "::Float",dependencies:[role],nonnull:true,hold:[]}
end
proof = derive.call(edge)
raise unless proof[:type] == "::Float | ::Integer" && proof[:proof][:tuples].size == 2
raise unless obj.neighbors(RankProbe.none,[]) == [1,2] && obj.gap(RankProbe.none,[]).is_a?(Integer)
raise unless obj.neighbors(RankProbe.all,[]) == [0.5,1.5] && obj.gap(RankProbe.all,[]).is_a?(Float)
raise unless obj.gap(RankProbe.order(:score),[1]) == 3.0
puts proof[:proof][:type]
facts.delete(minimum.location.start_offset)
raise if derive.call(edge)
# Replace the opaque step contract with the actual input and constant premises.
constant_src = branch_src.gsub("2 * 1","2 * UNIT").gsub("b - 1","b - UNIT").gsub("succ * 2","succ * UNIT")
klass.const_set(:UNIT,1)
klass.class_eval(constant_src)
producer = Prism.parse(constant_src).value.statements.body.first
sha = Digest::SHA256.hexdigest(producer.slice)
edge[:target] = [:neighbors,sha]
facts = {}
producer.breadth_first_search do |node|
  role = case node
  when Prism::CallNode
    {minimum: :nullable_number,maximum: :nullable_number,pluck: :pluck}[node.name]
  when Prism::ConstantReadNode
    :constant if node.name == :UNIT
  when Prism::LocalVariableReadNode
    :receiver if node.name == :items
  end
  if role
    row = {role:,boot:"test",source:sha,end:node.location.end_offset,dependencies:[role],hold:[]}
    case role
    when :constant then row[:type] = "::Integer"
    when :receiver then row.merge!(exact:"::Array",dispatch:["Array#count"])
    else row.merge!(type:"::Float",nonnull:true)
    end
    facts[node.location.start_offset] = row
  end
  false
end
raise unless derive.call(edge)[:proof][:type] == proof[:proof][:type]
raise unless obj.gap(RankProbe.none,[1,2]) == 3.0 && obj.gap(RankProbe.none,[]) == 1
facts.values.select { _1[:role] == :receiver }.each { _1[:dispatch] = ["Other#count"] }
raise if derive.call(edge)
puts "count contract checked"

require_relative "array_context"
outer = <<~SOURCE
  def calculate(scope, rest)
    items = [self, *rest]
    low, high = neighbors(scope, items)
    high - low
  end
SOURCE
klass.class_eval(outer)
context = lambda do |src,callee,inputs|
  body = Prism.parse(src).value.statements.body.first.body
  pos = body.body.grep(Prism::MultiWriteNode).first.value.location
  dispatch = {boot:"test",hold:[],target:[callee.name,Digest::SHA256.hexdigest(callee.slice)],
    caller:Digest::SHA256.hexdigest(body.slice),range:[pos.start_offset,pos.end_offset]}
  ArrayContext.solve(body,callee,"test",dispatch,inputs)
end
base = facts.reject { |_,v| v[:role] == :receiver }
raise if PluckPrefix.solve(producer,"test",base)
derived = context.call(outer,producer,base)
raise unless derived[:type] == "[::Float, ::Float]" && derived[:context][:element].nil?
raise if context.call(outer.sub("[self, *rest]","rest"),producer,base)
raise if context.call(outer.sub("low, high","items = rest; low, high"),producer,base)
raise unless obj.calculate(RankProbe.none,nil) == 2.0 && obj.calculate(RankProbe.none,[:a,1]) == 4.0
puts derived[:context][:param]
raise unless derived[:excluded][:bound][:minimum] == 1
unknown = context.call(outer.sub("self, *rest","*rest"),producer,base)
raise unless unknown[:type] == proof[:proof][:type] && !unknown[:excluded]
remaining = base.reject { |_,row| row[:role] == :nullable_number && row[:end] < constant_src.index("else") }
raise unless remaining.size < base.size && context.call(outer,producer,remaining)[:type] == derived[:type]
raise if context.call(outer.sub("self, *rest","*rest"),producer,remaining)
puts "nonempty narrows to #{derived[:type]}"
# The read before the test invalidates entry length, even if the later query
# had an independently supplied result type.
mutated = constant_src.sub("relation = scope.limit(2)","changed = items.clear\n  relation = scope.limit(2)")
mutated_fn = Prism.parse(mutated).value.statements.body.first
delta = mutated.bytesize - constant_src.bytesize
shifted = base.to_h { |k,v| [k+delta,v.merge(end:v[:end]+delta,source:Digest::SHA256.hexdigest(mutated_fn.slice))] }
raise if context.call(outer,mutated_fn,shifted)[:excluded]
klass.class_eval(mutated)
raise unless obj.calculate(RankProbe.none,[1]).is_a?(Integer)
require_relative "array_gap"
divide = outer.sub("high - low","gap = (high - low) / (items.count + 1)")
other = constant_src.sub("items.empty?","scope.none?")
other_fn = Prism.parse(other).value.statements.body.first
delta = other.bytesize - constant_src.bytesize
adjust = base.to_h { |k,v| [k+delta,v.merge(end:v[:end]+delta,source:Digest::SHA256.hexdigest(other_fn.slice))] }
gap_for = lambda do |source|
  body = Prism.parse(source).value.statements.body.first.body
  loc = body.body[1].value.location
  hit = {boot:"test",hold:[],target:[other_fn.name,Digest::SHA256.hexdigest(other_fn.slice)],
    caller:Digest::SHA256.hexdigest(body.slice),range:[loc.start_offset,loc.end_offset]}
  ArrayGap.solve(body,other_fn,"test",hit,adjust)
end
gap = gap_for.call(divide)
raise unless gap[:type] == "::Float | ::Integer" && gap[:minimum_divisor] == 1
raise if gap_for.call(divide.sub("+ 1","+ 0")) || gap_for.call(divide.sub("items.count","rest.count"))
klass.class_eval(other)
klass.class_eval(divide)
raise unless obj.calculate(RankProbe.none,[]) == 0 && obj.calculate(RankProbe.order(:score),[]) == 1.5
puts "gap local #{gap[:type]}"

require_relative "indexed_numeric"
indexed = divide.sub("\nend",<<~SOURCE)

  items.each.with_index(1) do |item,index|
    item.update!(score: low + (index * gap))
  end
end
SOURCE
indexed_for = lambda do |source|
  body = Prism.parse(source).value.statements.body.first.body
  loc = body.body[1].value.location
  hit = {boot:"test",hold:[],target:[other_fn.name,Digest::SHA256.hexdigest(other_fn.slice)],
    caller:Digest::SHA256.hexdigest(body.slice),range:[loc.start_offset,loc.end_offset]}
  IndexedNumeric.solve(body,other_fn,"test",hit,adjust)
end
result = indexed_for.call(indexed)
raise unless result[:argument] == "::Float | ::Integer" && result[:element].nil?
raise if indexed_for.call(indexed.sub("index * gap","item * gap"))
raise if indexed_for.call(indexed.sub("item.update!", "index = 'x'; item.update!"))
klass.class_eval(indexed)
klass.define_method(:update!) { |score:| @score = score }
klass.attr_reader(:score)
obj.calculate(RankProbe.none,[])
raise unless obj.score.is_a?(Integer)
obj.calculate(RankProbe.order(:score),[])
raise unless obj.score == 3.0
puts result.values_at(:index_type,:argument).inspect
require_relative "indexed_record"
RankProbe.const_set(:UNIT,1)
RankProbe.class_eval(other)
RankProbe.class_eval(indexed)
premise = {classes:[RankProbe],boot:"test",hold:[],closed:true,stable_elements:true,
  dependencies:["fixture:rest"],edge:result[:gap][:proof][:context][:edge]}
write = IndexedRecord.derive(result,premise)
raise unless write && write[:element] == "::RankProbe" && write[:cast] == "::Float"
raise if IndexedRecord.derive(result,premise.merge(closed:false))
raise if IndexedRecord.derive(result,premise.merge(stable_elements:false))
record = RankProbe.create!(score:100)
record.calculate(RankProbe.none,[])
raise unless record.reload.score == 1.0 && record.score.is_a?(Float)
record.calculate(RankProbe.where.not(id:record.id).order(:score),[])
raise unless record.reload.score == 3.0 && record.score.is_a?(Float)
RankProbe.define_method(:score=) { |value| super(value.to_f + 1) }
raise if IndexedRecord.derive(result,premise)
puts "record cast #{write[:cast]}"
