require_relative "element_delta"
require_relative "loop_strings"
def seed(body)
  tree=Prism.parse("def x; str=''; while cond; #{body}; end; str; end")
  raise unless tree.success?
  LoopStrings.seed(tree.value.statements.body.first)
end
raise unless seed("str += chr")
raise if seed("str += chr; str=1 if other")
raise if seed("return nil; str += chr")
raise if seed("str *= 2")
raise unless ElementDelta.cosmetic("Type `(::String | nil)` bad","Type `(nil | ::String)` bad")
raise if ElementDelta.cosmetic("Type `::String` bad","Type `(nil | ::String)` bad")
raise if ElementDelta.cosmetic("Type `::String` bad","Type `::String` other")
bad={"drift"=>[[[],{"return_type"=>"::String"},{"return_type"=>"::Integer"}]],"missing"=>[],"added"=>[],"errors_added"=>[],"errors_removed"=>[]}
begin
  ElementDelta.verify(bad,[])
  abort "unexpected type drift accepted"
rescue RuntimeError
end
puts "loop and element checks OK"
