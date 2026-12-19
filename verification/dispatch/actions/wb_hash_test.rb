require "prism"
require_relative "wb_reader_path"
require_relative "wb_hash_path"
check=lambda do |literal,expr|
  tree=Prism.parse("H=#{literal}; def query; #{expr}; end")
  raise unless tree.success?
  nodes=[tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  HashPath.inspect_exit(nodes.grep(Prism::DefNode).first,nodes)
end
expr='H.fetch(@key, :missing)'
edge=check.call('{x: :ok}.freeze',expr)
raise unless edge[:hit]==["ok"] && edge[:miss]=="missing"
raise if check.call('{x: :ok}',expr)
raise if check.call('{x: 1}.freeze',expr)
raise if check.call('{**other}.freeze',expr)
raise if check.call('{x: :ok}.freeze','H.fetch(@key, nil)')
raise if check.call('{x: :ok}.freeze','H.fetch(@key, :missing) { 42 }')
raise unless check.call('{}','{x: nil, y: false}.compact')[:reason]
