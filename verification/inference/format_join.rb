# frozen_string_literal: true
require_relative "rescued_body"

# The negotiated handler's normal value joins explicit exits of the
# enclosing action. A missing handler returns nil. A failed negotiation
# raises. No narrowing assumes a particular request format.
module FormatJoin
  module_function

  def leaves(node,row,api,raises)
    case node
    when Prism::ReturnNode
      args = node.arguments&.arguments.to_a
      return [{types:["nil"],bare:node.location.start_offset}] if args.empty?
      leaves(args.first,row,api,raises) if args.one?
    when Prism::IfNode,Prism::UnlessNode
      a = leaves(node.statements&.body&.last,row,api,raises) or return
      other = Prism::IfNode === node ? node.subsequent : node.else_clause
      return a+[{types:["nil"],implicit:node.location.start_offset}] unless other
      other = other.statements&.body&.last if Prism::ElseNode === other
      b = leaves(other,row,api,raises) or return
      a+b
    when Prism::CallNode
      return if node.receiver || node.block || !ControllerOrigins.compatible?(node)
      site = NormalTailGraph.site(row,node)
      return [{types:[],site:,requires:"standard Kernel#raise"}] if raises && node.name == :raise
      contract = api[node.name] or return
      [contract.merge(site:)]
    else
      type = TailOrigins.value(node) or return
      [{types:[type],literal:node.location.start_offset}]
    end
  end

  def collector(call,row,api,raises)
    return unless Prism::CallNode === call && call.name == :respond_to && !call.receiver && !call.arguments
    block = call.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body
    params = block.parameters
    return unless Prism::BlockParametersNode === params && params.parameters&.compact_child_nodes&.one?
    param = params.parameters.requireds.first
    return unless Prism::RequiredParameterNode === param
    seen = []
    block.body.body.flat_map do |send|
      return unless Prism::CallNode === send && !send.arguments && !send.safe_navigation? &&
        Prism::LocalVariableReadNode === send.receiver && send.receiver.name == param.name &&
        send.receiver.depth.zero? && %i[html json any rss xml text].include?(send.name) && !seen.include?(send.name)
      seen << send.name
      handler = send.block
      if handler
        return unless Prism::BlockNode === handler && !handler.parameters && Prism::StatementsNode === handler.body
        values = leaves(handler.body.body.last,row,api,raises) or return
      else
        return if send.name == :any
        values = [{types:["nil"],empty:true}]
      end
      values.map { _1.merge(format:send.name,registration:send.location.start_offset) }
    end
  end

  def solve(rows,api,raises:true)
    rows.filter_map do |key,row|
      next unless row[:path].include?("/app/controllers/") && key[1] == :instance
      fn = row[:fn]
      next unless Prism::StatementsNode === fn.body
      nodes = [fn]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      next if nodes.drop(1).any? { |n| %i[break_node next_node redo_node retry_node def_node
        lambda_node begin_node rescue_modifier_node yield_node].include?(n.type) }
      returns = nodes.grep(Prism::ReturnNode).map { leaves(_1,row,api,raises) }
      next if returns.any?(&:nil?)
      tail = fn.body.body.last
      normal = collector(tail,row,api,raises) || leaves(tail,row,api,raises)
      next unless normal
      exits = (normal+returns.flatten(1)).uniq
      next unless exits.any? { _1[:format] || _1[:site]&.last == :raise }
      types = exits.flat_map { _1[:types] }.uniq
      next if types.empty?
      [key,row.except(:fn).merge(exits:,types:,verified:false,
        assumes:"standard controller lookup, MIME collector and registered handlers; render assumptions per arm")]
    end.to_h
  end
end
