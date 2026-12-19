require "prism"

# Exact source subset. Do not admit extra sends, forwarding or exits.
def recover(source)
  parsed=Prism.parse(source)
  return unless parsed.success?
  cls=parsed.value.statements.body.first
  return unless Prism::ClassNode===cls && cls.body
  facts={}
  rebuilt="class Drain\n"
  cls.body.body.each do |method|
    return unless Prism::DefNode===method && method.body
    name=method.name.to_s
    return if facts.key?(name)
    assignment=method.body.body.first
    return unless Prism::LocalVariableWriteNode===assignment
    call=assignment.value
    return unless Prism::CallNode===call && Prism::ArrayNode===call.receiver
    values=call.receiver.elements.map do |node|
      case node
      when Prism::IntegerNode then [node.value,"::Integer"]
      when Prism::StringNode then [node.unescaped,"::String"]
      when Prism::TrueNode then [true,"bool"]
      when Prism::FalseNode then [false,"bool"]
      else return
      end
    end
    names=values.map(&:last).uniq
    return unless names.one?
    facts[name]=[values.map(&:last),call.receiver.elements.map(&:slice)]
    rebuilt<<"  def self.#{name}\n    e = #{values.map(&:first).inspect}.each\n    Kernel.loop { e.next }\n  end\n"
  end
  facts if !facts.empty? && source==rebuilt+"end\n"
end
