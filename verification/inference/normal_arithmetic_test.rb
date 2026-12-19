require_relative "normal_arithmetic"
builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
require_relative "normal_arithmetic_case"
source = ArithmeticCase::SOURCE
Object.class_eval(source)
tree = Prism.parse(source).value
site = tree.breadth_first_search { |n| Prism::CallNode === n && n.name == :consume }
inputs = {}
nodes = [site]
nodes.each do |node|
  nodes.concat(node.compact_child_nodes)
  next unless Prism::CallNode === node && %i[page size].include?(node.name)
  inputs[[node.location.start_offset,node.location.end_offset,node.name]] = {
    boot:"example",id:node.name,sha:Digest::SHA256.hexdigest(source),complete:true,
    type:node.name == :page ? "::Integer?" : "::Integer"}
end
fact = {start:site.location.start_offset,end:site.location.end_offset,boot:"example",target:"Window#consume",
  complete:true,sha:Digest::SHA256.hexdigest(source)}
run = ->(edges) { NormalArithmetic.argument(source,"example",fact,edges,builder) }
row = run.call(inputs) or raise
raise unless row[:argument] == "::Integer" && row[:row][:raises].map(&:last) == ["::NoMethodError"]
raise if run.call({}) || run.call(inputs.transform_values { _1.merge(complete:false) })
raise if run.call(inputs.transform_values { _1.merge(sha:"changed") })
raise unless run.call(inputs.transform_values { _1.merge(type:"::Integer") })[:row][:raises].empty?
cold = Window.allocate
begin
  cold.start
  raise
rescue NoMethodError => error
  raise unless error.name == :- && cold.offset.nil?
end
[1,2,"3",nil].each do |value|
  object = Window.new(value)
  raise unless Integer === object.start && object.offset == (object.page-1)*20
end
