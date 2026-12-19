# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:grouped] }
positions = JSON.parse(File.read(file))["positions"]
check = ->(p) { TotalCount.classify(row,:@results_count,flow.facts["models"],p,boot) }
summary = check.call(positions)
raise unless summary.last[:edges].any? { _1[2] == :and! && Hash === _1.last }
%w[joins! where or].each do |name|
  raise name if check.call(positions.reject { _1.first.last == name })
end
["A.where(id: 1).or(B.where(id: 2))","other","A.where(id: 1).or(A.where(id: 2)).to_a"].each do |rhs|
  raise rhs if Intersection.shape(Prism.parse("query.joins!(:user).and!(#{rhs})").value.statements.body.first)
end
if ARGV[2]
  ast = Prism.parse_file(File.join(ARGV[2],"app/models/search.rb"))
  method = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :perform_comment_search! }
  prefix = method.body.body.drop(1).take_while { _1.location.start_line < 202 }
  tree = prefix.dup
  tree.each { tree.concat(_1.compact_child_nodes) }
  uses = QueryEffects.uses(prefix,:query)
  p uses.map { [_1.location.start_line,_1.name] }.sort
  tail = tree.grep(Prism::CallNode).find { _1.name == :and! && uses.include?(_1.receiver) }
  raise unless Intersection.shape(tail).first == "Story" && QueryEffects.discarded?(tree,tail)
end
