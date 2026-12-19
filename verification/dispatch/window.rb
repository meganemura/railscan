# No explicit Ruby-level callback in argument evaluation. This is a local
# fact only: concurrent writes, trace hooks and earlier effects remain open.
module Window
  def self.reason(call)
    return :block if call.block
    return :empty unless call.arguments
    call.arguments.arguments.each do |arg|
      case arg
      when Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::IntegerNode,
           Prism::FloatNode, Prism::SymbolNode, Prism::StringNode, Prism::SelfNode,
           Prism::LocalVariableReadNode
        next
      else
        return :open
      end
    end
    :simple
  end
end
