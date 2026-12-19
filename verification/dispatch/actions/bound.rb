require_relative "exits"

class Bound < Exits
  def initialize(facts, helpers)
    super(helpers:helpers)
    @facts = facts
  end

  def visit(n)
    return super unless Prism::CallNode === n && Prism::ConstantReadNode === n.receiver &&
      !n.safe_navigation? && !n.block
    args = n.arguments&.arguments || []
    shape = n.name == :new && args.empty?
    shape ||= n.name == :where && args.one? && Prism::KeywordHashNode === args.first &&
      args.first.elements.one? && args.first.elements.first.slice == "id: 1"
    return super unless shape && (fact = @facts[[n.receiver.slice,n.name]])
    value(n,fact.fetch(:type),[fact])
  end
end

def bind_model(root,row)
  receiver,selector,file,sha = row.values_at(:receiver,:selector,:file,:sha)
  return unless receiver == row[:expected_receiver]
  expected = {new:"ActiveRecord::Inheritance::ClassMethods",where:"ActiveRecord::Querying"}
  return unless row[:owner] == expected.fetch(selector.to_sym) && sha == Digest::SHA256.file(file).hexdigest
  path = "#{root}/sig/sigfactory/#{receiver.downcase}.rbs"
  src = File.read(path)
  return unless row[:signature] == Digest::SHA256.hexdigest(src)
  classes = RBS::Parser.parse_signature(src).last.grep(RBS::AST::Declarations::Class)
  c = classes.select { _1.name.to_s == "::#{receiver}" }
  return unless c.one?
  m = c.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == selector.to_sym && _1.kind == :singleton }
  return unless m.one?
  overloads = m.first.overloads.select do |o|
    f = o.method_type.type
    f.required_positionals.empty? && f.required_keywords.empty? && f.optional_keywords.key?(:id) &&
      !o.method_type.block&.required
  end
  return unless overloads.one?
  type = overloads.first.method_type.type.return_type.to_s
  if selector == "where"
    return unless type == "::#{receiver}::ActiveRecord_Relation" && classes.any? { _1.name.to_s == type }
  else
    return unless type == "::#{receiver} & ::#{receiver}::_Unsaved"
    type = "(#{type})"
  end
  row.merge(type:,path:,decl:c.first.name.to_s,offset:m.first.location.start_pos,
    signature:Digest::SHA256.hexdigest(src))
end

def solve(nodes,facts,sha)
  helpers = {}
  loop do
    prev = helpers.size
    nodes.each do |n|
      next if helpers.key?(n.name)
      plan = Bound.new(facts,helpers).result(n)
      next unless plan[:type]
      id = "#{sha}@#{n.name_loc.start_offset}"
      helpers[n.name] = {id:,types:plan[:exits].reject { _1[:kind] == :raise }.map { _1[:type] }.uniq,plan:}
      RBS::Parser.parse_signature("class ExampleController\n def #{n.name}: () -> (#{plan[:type]})\nend")
    end
    break if prev == helpers.size
  end
  helpers
end

root,ledger,out = ARGV
src = File.read(File.join(__dir__,"model_probe.rb"))
nodes = Prism.parse(src).value.statements.body.first.body.body.reverse
rows = JSON.parse(File.read(ledger),symbolize_names:true)
facts = rows.group_by { [_1[:receiver],_1[:selector].to_sym] }.filter_map do |key,rs|
  fact = bind_model(root,rs.first) if rs.one?
  [key,fact] if fact
end.to_h
run = ->(map) { solve(nodes,map,Digest::SHA256.hexdigest(src)) }
full = run.call(facts)
raise unless full.size == 6 && !full.key?(:empty) && run.call({}).empty?
loss = {new:[:build,:make],where:[:index,:forward,:twice]}.map do |selector,want|
  key = ["Coupon",selector]
  fact = facts.fetch(key)
  [:sha,:owner,:receiver,:signature].each { |k| raise k.inspect if bind_model(root,fact.merge(k=>nil)) }
  off = run.call(facts.except(key))
  raise unless (full.keys - off.keys).sort == want.sort && off == full.slice(*off.keys)
  [selector,want]
end.to_h
p full.transform_values { _1[:plan][:type] }
File.write(out,JSON.pretty_generate({full:,loss:,denominator:nodes.size,accepted:false,
  assumptions:["unchanged boot and generated RBS","standard APIs","closed same-owner calls in this fixture"]}))
