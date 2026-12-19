# frozen_string_literal: true
require_relative "memo_tail_dispatch"
require_relative "tail_origins"
root = ARGV.fetch(0)
files = Dir["#{root}/app/**/*.rb"].sort.to_h { |path| [path,File.read(path)] }
total = files.values.sum do |src|
  nodes = [Prism.parse(src).value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::DefNode).size
end
rows = NormalTailGraph.index(files)
getters,edges = MemoTailDispatch.build(rows,models:["User"],closed:rows.keys.map(&:first).uniq,boot:"hypothesis only")
seeds = TailOrigins.seeds(rows,getters)
initial = NormalTailGraph.solve(rows,{})
before = NormalTailGraph.solve(rows,edges)
after = NormalTailGraph.solve(rows,edges,seeds:)
raise unless before.all? { |key,proof| after.fetch(key)[:types] == proof[:types] }
counts = {files:files.size,defs:total,indexed:rows.size,initial:initial.size,linked:before.size,
  seeds:seeds.size,final:after.size,unresolved:total-after.size}
puts JSON.generate(counts)
after.each { |key,proof| puts JSON.generate(proof) }
missing = rows.reject { |key,_| after.key?(key) }
groups = missing.values.group_by do |row|
  body = row[:fn].body
  node = Prism::StatementsNode === body ? body.body.last : body
  case node
  when Prism::CallNode
    node.block ? :block_send : :send
  when Prism::IfNode,Prism::UnlessNode then :branch
  when nil then :empty
  else node.type
  end
end
reasons = groups.transform_values(&:size).merge(not_indexed:total-rows.size)
raise unless reasons.values.sum == counts[:unresolved]
warn JSON.generate(reasons.sort_by { |_,count| -count }.to_h)
warn JSON.generate(groups.fetch(:send,[]).map { _1[:fn].body.body.last.name }.tally.sort_by { |_,n| -n }.take(15))
