# frozen_string_literal: true
module ScopeBranches
  module_function

  def block_state(block,env)
    return unless Prism::StatementsNode === block && block.body.any?
    locals = env.dup
    block.body[0...-1].each do |write|
      return unless Prism::LocalVariableWriteNode === write
      value = state(write.value,locals)
      return unless value
      locals[write.name] = value
    end
    state(block.body.last,locals)
  end

  def state(expr,env)
    case expr
    when Prism::LocalVariableReadNode
      env[expr.name] if expr.depth.zero?
    when Prism::IfNode
      return unless Prism::ElseNode === expr.subsequent
      left = block_state(expr.statements,env)
      right = block_state(expr.subsequent.statements,env)
      left if left && left == right
    when Prism::CallNode
      return if expr.block || expr.safe_navigation?
      receiver = expr.receiver ? state(expr.receiver,env) : :plain
      args = expr.arguments&.arguments || []
      case expr.name
      when :all
        receiver if args.empty? && !expr.receiver
      when :where
        if args.empty?
          [:where_chain,receiver] if receiver == :plain
        elsif args.one? && Prism::KeywordHashNode === args.first && receiver == :plain
          :plain
        end
      when :not
        :plain if receiver == [:where_chain,:plain] && args.one? && Prism::KeywordHashNode === args.first
      when :or
        :plain if receiver == :plain && args.one? && state(args.first,env) == :plain
      end
    end
  end

  def plain?(expr)
    tree = [expr]
    tree.each { tree.concat(_1.compact_child_nodes) }
    return false if tree.any? do |n|
      [Prism::ReturnNode,Prism::NextNode,Prism::BreakNode,Prism::BlockNode,Prism::LambdaNode,
       Prism::LocalVariableOrWriteNode,Prism::LocalVariableAndWriteNode,Prism::LocalVariableOperatorWriteNode,
       Prism::MultiWriteNode].any? { _1 === n } ||
        (Prism::CallNode === n && (n.name.to_s.end_with?("!") || [:eval,:binding,:send,:public_send].include?(n.name)))
    end
    # Do not let a predicate or hash expression rebind a relation local.
    writes = tree.grep(Prism::LocalVariableWriteNode)
    direct = tree.grep(Prism::IfNode).flat_map do |n|
      [n.statements,(n.subsequent.statements if Prism::ElseNode === n.subsequent)].compact.flat_map(&:body)
    end
    writes.all? { direct.include?(_1) } && state(expr,{}) == :plain
  end
end
