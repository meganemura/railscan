# frozen_string_literal: true
require_relative "array_gap"
require_relative "identity_exit"

module IndexedNumeric
  module_function

  def infer(node,env)
    case node
    when Prism::LocalVariableReadNode then env[[node.name,node.depth]]
    when Prism::FloatNode then "::Float"
    when Prism::IntegerNode then "::Integer"
    when Prism::ParenthesesNode
      return unless Prism::StatementsNode === node.body && node.body.body.one?
      infer(node.body.body.first,env)
    when Prism::CallNode
      return unless [:+,:-,:*,:/].include?(node.name) && ArrayGap.binary?(node,node.name)
      types = [infer(node.receiver,env),infer(node.arguments.arguments.first,env)]
      return unless types.all? { %w[::Float ::Integer].include?(_1) }
      types.include?("::Float") ? "::Float" : "::Integer"
    end
  end

  def solve(body,producer,boot,edge,sites)
    gap = ArrayGap.solve(body,producer,boot,edge,sites)
    return unless gap
    bind,write,assignment,loop_node = body.body.each_cons(4).find do |_,stmt,_,_|
      Prism::MultiWriteNode === stmt && stmt.value.location.start_offset == edge[:range].first
    end
    return unless Prism::CallNode === loop_node && loop_node.name == :with_index && !loop_node.safe_navigation?
    args = loop_node.arguments&.arguments
    return if args && !(args.one? && Prism::IntegerNode === args.first)
    each = loop_node.receiver
    return unless Prism::CallNode === each && each.name == :each && !each.arguments && !each.block && !each.safe_navigation?
    return unless Prism::LocalVariableReadNode === each.receiver && each.receiver.name == bind.name &&
      each.receiver.depth == bind.depth && assignment.name != bind.name
    block = loop_node.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
    params = block.parameters.parameters&.compact_child_nodes
    return unless params&.size == 2 && params.all? { Prism::RequiredParameterNode === _1 } && params.map(&:name).uniq.size == 2
    item,index = params
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    call = block.body.body.first
    return unless Prism::CallNode === call && !call.block && !call.safe_navigation? && call.arguments&.arguments&.one?
    return unless IdentityExit.same?(call.receiver,item.name)
    hash = call.arguments.arguments.first
    return unless Prism::KeywordHashNode === hash && hash.elements.one?
    pair = hash.elements.first
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
    types = gap[:proof][:tuples].each_with_index.map do |tuple,i|
      env = write.lefts.zip(tuple).to_h { |n,t| [[n.name,n.depth+1],t] }
      env[[assignment.name,assignment.depth+1]] = gap[:alternatives][i]
      env[[index.name,0]] = "::Integer"
      infer(pair.value,env)
    end
    return unless types.all?
    {index:index.name,index_type:"::Integer",element:nil,method:call.name,key:pair.key.unescaped,
      range:[pair.value.location.start_offset,pair.value.location.end_offset],argument:types.uniq.sort.join(" | "),
      gap:,verified:false,requires:"standard Array#each and Enumerator#with_index, numeric operators, no captured local mutation"}
  end
end
