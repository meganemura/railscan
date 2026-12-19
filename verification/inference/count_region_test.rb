# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:simple] }
positions = JSON.parse(File.read(file))["positions"]
check = ->(p) { CountRegion.classify(row,:@results_count,flow.facts["models"],p,boot) }
raise unless check.call(positions).last[:effects].size == 4
%w[merge! joins! joins search where or dup count].each do |name|
  raise name if check.call(positions.reject { _1.first.last == name })
end
["query.merge!(Order.where(id: 1))","query.merge!(Order.where(id: 1)) if @ok"].each do |stmt|
  ["x = (#{stmt})","mutate(#{stmt.split(' if').first})"].each do |src|
    parsed = Prism.parse("query = nil; " + src)
    raise unless parsed.success?
    tree = parsed.value.statements.body.drop(1)
    use = QueryEffects.uses(tree,:query).fetch(0)
    tree.each { tree.concat(_1.compact_child_nodes) }
    raise src if QueryEffects.discarded?(tree,use)
  end
end
if ARGV[2]
  scopes = CountScopeGraph.index(ARGV[2])
  ast = Prism.parse_file(File.join(ARGV[2],"app/models/search.rb"))
  method = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :perform_story_search! }
  prefix = method.body.body.drop(1).take_while { _1.location.start_line < 308 }
  tree = prefix.dup
  tree.each { tree.concat(_1.compact_child_nodes) }
  effects = QueryEffects.uses(prefix,:query).map do |op|
    raise unless QueryEffects.discarded?(tree,op)
    [op.location.start_line,CountRegion.shape(op,scopes).fetch(:kind)]
  end
  p effects.sort
end
