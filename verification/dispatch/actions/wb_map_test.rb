require "prism"
require_relative "wb_reader_path"
require_relative "wb_map_path"
src='class C; attr_reader :items; def initialize(x); @items=Array(x).map { |v| v }; end; def f; items.map { |v| "a#{v}" }; end; end'
check=lambda do |s|
  tree=Prism.parse(s)
  raise unless tree.success?
  nodes=[tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  MapPath.prove(nodes.grep(Prism::DefNode).find { _1.name==:f }.body.body.first,nodes)
end
raise unless check.call(src)
raise if check.call(src.sub("Array(x)","x"))
raise if check.call(src.sub("items.map","items&.map"))
raise if check.call(src.sub("def f","def reset; @items=nil; end; def f"))
raise if check.call(src.sub('"a#{v}"','v'))
