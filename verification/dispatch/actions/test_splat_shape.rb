require "steep"
require "parser/current"

pair=Steep::AST::Types::Tuple.new(types:[Steep::AST::Builtin::String.instance_type]*2)
node=Parser::CurrentRuby.parse("accept(*@pair)").children.last
wrapped=Steep::TypeInference::SendArgs::PositionalArgs::NodeTypePair.new(node:node,type:pair).node_type
p [pair.to_s,wrapped.to_s]
def accept(a=nil,b=nil)
  [a,b]
end
@pair=["a","b"]
raise unless accept(*@pair)==@pair
raise if accept(*[@pair])==@pair
begin
  accept(*(@pair+["c"]))
  raise
rescue ArgumentError
end
