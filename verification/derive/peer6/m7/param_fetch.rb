require "rbs"
expected = {"conditional"=>"[X] (X) -> (::Integer | X)", "other"=>"[X] (X) -> X"}
def valid?(source, expected)
  _, directives, decls = RBS::Parser.parse_signature(source)
  return false unless directives.empty? && decls.size==1
  c=decls.first
  return false unless c.is_a?(RBS::AST::Declarations::Class) && c.name.to_s=="KeyProbe"
  c.members.map do |m|
    return false unless m.kind==:instance && m.overloads.size==1
    t=m.overloads.first.method_type
    return false unless t.type_params.map(&:name)==[:X] && t.type.required_positionals.first.type.is_a?(RBS::Types::Variable)
    [m.name.to_s,t.to_s]
  end==expected.to_a
end
s=File.read(ARGV.fetch(0))
raise unless valid?(s,expected)
raise if valid?(s.sub("(::Integer | X)","X"),expected)
raise if valid?(s.sub("-> X","-> ::Integer"),expected)
require_relative "hash_fetch"
