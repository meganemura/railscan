# frozen_string_literal: true
module MapForward
  module_function

  # A unique private entry that consumes its only argument as a receiver.
  def resolve(cls,nodes,call)
    return unless RelationSpine.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one?
    return unless nodes.grep(Prism::CallNode).count { _1.name == call.name } == 1
    members = cls.body.body
    return unless members.grep(Prism::CallNode).any? do |decl|
      decl.name == :private && !decl.receiver && decl.arguments&.arguments&.any? do |a|
        Prism::SymbolNode === a && a.unescaped == call.name.to_s
      end
    end
    defs = members.grep(Prism::DefNode).select { !_1.receiver && _1.name == call.name }
    return unless defs.one?
    fn = defs.first
    params = fn.parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds &&
      Prism::RequiredParameterNode === params.requireds.first && Prism::StatementsNode === fn.body && fn.body.body.one?
    map = fn.body.body.first
    return unless Prism::CallNode === map && map.name == :map && !map.arguments && !map.safe_navigation? &&
      Prism::BlockArgumentNode === map.block && Prism::SymbolNode === map.block.expression &&
      Prism::LocalVariableReadNode === map.receiver && map.receiver.name == params.requireds.first.name
    {callee:call.name,parameter:map.receiver.name,at:call.message_loc.start_offset,line:call.message_loc.start_line,map:}
  end
end
