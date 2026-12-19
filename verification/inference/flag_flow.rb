# frozen_string_literal: true
require "prism"
require "rbs"
require "digest"

module FlagFlow
  module_function

  # Failure implies a truthy flag; the converse is not required.
  def derive(fn,source:,result:,target:)
    return unless Prism::StatementsNode === fn.body
    assign,guard,*tail = fn.body.body
    return unless Prism::LocalVariableWriteNode === assign && Prism::IfNode === assign.value
    test = assign.value.predicate
    return unless Prism::CallNode === test && test.name == :! && !test.safe_navigation? && !test.arguments && !test.block
    return unless Prism::ParenthesesNode === test.receiver && Prism::StatementsNode === test.receiver.body && test.receiver.body.body.one?
    bind = test.receiver.body.body.first
    return unless Prism::LocalVariableWriteNode === bind && bind.name != assign.name
    lookup = bind.value
    return unless Prism::CallNode === lookup && !lookup.safe_navigation? && !lookup.block && !lookup.receiver && !lookup.arguments
    return unless lookup.location.start_offset == source && target.last == lookup.name.to_s
    failure = assign.value.statements
    return unless failure&.body&.one? && [Prism::StringNode,Prism::TrueNode,Prism::SymbolNode].include?(failure.body.first.class)
    return unless Prism::IfNode === guard && !guard.subsequent && Prism::ReturnNode === guard.statements&.body&.last
    flag = guard.predicate
    return unless Prism::LocalVariableReadNode === flag && flag.name == assign.name
    type = RBS::Parser.parse_type(result)
    return unless RBS::Types::Optional === type && RBS::Types::ClassInstance === type.type
    return unless type.type.args.empty? && type.type.name.to_s.start_with?("::")
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.each do |n|
      next if n.equal?(bind) || n.equal?(assign)
      return if Prism::BlockNode === n && n.parameters&.breadth_first_search { |p| p.respond_to?(:name) && [bind.name,assign.name].include?(p.name) }
      return if n.class.name.start_with?("Prism::LocalVariable") && !n.is_a?(Prism::LocalVariableReadNode) && [bind.name,assign.name].include?(n.name)
      return if Prism::CallNode === n && [:binding,:eval,:local_variable_set].include?(n.name)
      return if [:lambda_node,:def_node,:for_node,:match_write_node].include?(n.type)
    end
    uses = tail.flat_map do |stmt|
      queue = [stmt]
      queue.each { queue.concat(_1.compact_child_nodes) }
      queue.filter_map do |n|
        next unless Prism::LocalVariableReadNode === n && n.name == bind.name
        n.location.start_offset
      end
    end
    return if uses.empty?
    {source:,target:,result:,uses:,local:bind.name,after:type.type.to_s,sha:Digest::SHA256.hexdigest(fn.slice),
      failure:failure.location.start_offset,exit:guard.statements.body.last.location.start_offset,
      requires:"unique dispatch, ordinary nil negation, no reflective local mutation, normal flow only",verified:false}
  end
end
