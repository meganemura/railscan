require_relative "tag_builder_flow"
[TagBuilderFlow::OLD,TagBuilderFlow::OLD.sub("(untyped)","(?)")].each do |line|
  src = "interface ::Sample::_View\n#{line}\nend\n"
  raise unless TagBuilderFlow.specialize(src,[])==src
  out = TagBuilderFlow.specialize(src,["::Sample::_View"])
  method = RBS::Parser.parse_signature(out).last.first.members.first
  raise unless method.overloads.size==2 && method.overloads.first.method_type.type.return_type.to_s==TagBuilderFlow::BUILDER
  raise unless out.include?("| "+line.delete_prefix("  def tag: "))
  raise unless TagBuilderFlow.specialize(out,["::Sample::_View"])==out
end
