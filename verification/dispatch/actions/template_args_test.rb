require_relative "template_args"
require_relative "string_paths"
def check(source,expected)
  tree=Prism.parse(source)
  raise unless tree.success?
  call=AssociationGuard.nodes(tree.value,Prism::CallNode).find { _1.name==:helper }
  got=TemplateArgs.contract(call.arguments.arguments.first,tree.value,["known_path"])
  raise source unless got==expected
end
check('helper("s")',"literal")
check("helper(known_path)","route:known_path")
check("helper(other.known_path)",nil)
check("helper(missing_path)",nil)
check("%w[a b].each { |v| helper(v) }","literal array each")
check("%w[a b].each { |v| v=1; helper(v) }",nil)
check("[1].each { |v| helper(v) }",nil)
check("helper(raw(x))","raw")
raise unless StringPaths.leaves(Prism.parse("x if test").value.statements).include?(nil)
raise unless StringPaths.leaves(Prism.parse("if a; x; else; y; end").value.statements).size==2
puts "template arguments OK"
