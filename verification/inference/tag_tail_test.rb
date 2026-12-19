require_relative "tag_tail"

def candidate(body,other=false)
  tree = Prism.parse("def f; #{body}; end")
  raise unless tree.success?
  fn = tree.value.statements.body.first
  pairs = {}
  nodes = [fn]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::CallNode).each do |n|
    k = [n.location.start_offset,n.location.end_offset,n.name.to_s]
    a = {"kind"=>"typed","method_decls"=>[TagBuilderFlow::BUILDER+"#"+n.name.to_s],
      "return_type"=>n.name==:tag ? TagBuilderFlow::BUILDER : "untyped"}
    pairs[k] = [a,other ? a.merge("method_decls"=>["Other#x"]) : a.dup]
  end
  TagTail.edge(fn,pairs)
end
raise unless candidate("tag.custom_element").first=="custom_element"
raise if candidate("tag.custom_element",true)
raise if candidate("tag&.custom_element")
raise if candidate("return nil if ok; tag.custom_element")
raise if candidate("tag.custom_element { break }")
