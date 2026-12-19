require_relative "presence_flow"
require "active_support/core_ext/object/blank"
def infer(src,types={})
  tree = Prism.parse("def f; #{src}; end")
  raise src unless tree.success?
  PresenceFlow.derive(tree.value.statements.body.first,"Item",types)&.fetch(:type)
end
types = {["singleton",:list]=>"::Array[::Item]",["instance",:labels]=>"::Array[::String]"}
expr = "if enabled?; list.flat_map(&:labels).uniq.presence || [:unknown]; end"
raise unless infer(expr,types) == "(::Array[::String] | [:unknown] | nil)"
raise if infer(expr,types.except(["instance",:labels]))
raise if infer(expr.sub("flat_map","map"),types)
raise if infer(expr.sub("end","else; false; end"),types)
raise unless infer('value.to_s.strip.presence || "other"') == "::String"
raise if infer('value.to_s.strip.presence || nil')
raise if infer('value.parameterize.presence || "other"')
raise unless infer('value.parameterize.presence || "other"',{["instance",:value]=>"::String?"}) == "::String"
item = Struct.new(:labels)
result = ->(enabled,list) { list.flat_map(&:labels).uniq.presence || [:unknown] if enabled }
raise unless result.call(false,[]).nil? && result.call(true,[]) == [:unknown]
raise unless result.call(true,[item.new(["one","one"])]) == ["one"]
puts "presence outcomes OK"
