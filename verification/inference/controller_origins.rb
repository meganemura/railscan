# frozen_string_literal: true
require_relative "tail_origins"
require_relative "break_transfer"

module ControllerOrigins
  module_function
  def contracts(file)
    data = JSON.parse(File.read(file))
    data.fetch("contracts").filter_map do |contract|
      next unless contract.fetch("name").match?(%r{\Aactionpack/controller_(results|renders):})
      members = contract.fetch("typed")
      next unless members.one?
      member = members.first
      next if member["partial"]
      type = member.fetch("type").split(" -> ").last
      next unless %w[true ::Integer ::String].include?(type)
      [member.fetch("name").to_sym,{types:[type],contract:contract["name"],assumed:contract["assumed"],
        digest:Digest::SHA256.hexdigest(JSON.generate(contract)),member:}]
    end.to_h
  end

  def compatible?(node)
    return false if node.arguments&.arguments&.any? { |a| %i[splat_node forwarding_arguments_node].include?(a.type) }
    return true unless node.name == :render
    node.arguments&.arguments.to_a.all? do |arg|
      next false if Prism::LocalVariableReadNode === arg || Prism::CallNode === arg
      next true if Prism::StringNode === arg || Prism::SymbolNode === arg
      next false unless Prism::KeywordHashNode === arg || Prism::HashNode === arg
      arg.elements.all? do |pair|
        next false unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
        case pair.key.unescaped
        when "stream" then %i[false_node nil_node].include?(pair.value.type)
        when "plain","html","body" then %i[string_node interpolated_string_node].include?(pair.value.type)
        else true
        end
      end
    end
  end

  def leaves(node,row,sites)
    case node
    when Prism::ReturnNode
      args = node.arguments&.arguments || []
      return if args.size > 1
      return [{types:["nil"],bare:node.location.start_offset}] if args.empty?
      leaves(args.first,row,sites)
    when Prism::IfNode,Prism::UnlessNode
      left = node.statements&.body&.last or return
      a = leaves(left,row,sites) or return
      other = Prism::IfNode === node ? node.subsequent : node.else_clause
      return a + [{types:["nil"],implicit:node.location.start_offset}] unless other
      other = other.statements&.body&.last if Prism::ElseNode === other
      b = leaves(other,row,sites) or return
      a+b
    when Prism::CallNode
      return if node.receiver || node.block || !compatible?(node)
      key = NormalTailGraph.site(row,node)
      fact = sites[key] or return
      return unless fact[:complete] == true && fact[:dependencies]&.any? && fact.dig(:member,"name") == node.name.to_s
      [fact.merge(site:key)]
    else
      type = TailOrigins.value(node) or return
      [{types:[type],literal:node.location.start_offset}]
    end
  end

  def guarded_jump(value,fn)
    return unless Prism::CallNode === value && Prism::BlockNode === value.block
    body = value.block.body
    return unless Prism::StatementsNode === body && body.body.size == 2
    guard,jump = body.body
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
    ret = guard.statements.body.first
    return unless Prism::ReturnNode === ret && Prism::BreakNode === jump
    # This copy represents only the guard-false continuation. The
    # enclosing exit scan still visits the original return and its value.
    residual = value.copy(block:value.block.copy(body:body.copy(body:[jump])))
    fact = BreakTransfer.exit_fact(residual,fn) or return
    fact.merge(nonlocal:ret.location.start_offset,guard:guard.location.start_offset)
  end

  def derive(row,sites,nonlocal:false,incidental:false)
    fn = row[:fn]
    return unless Prism::StatementsNode === fn.body
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    # The framework call consumes but does not return this argument.
    # Accept only a closed iterator expression in a previous assignment.
    jumps = {}
    fn.body.body[0...-1].grep(Prism::LocalVariableWriteNode).each do |stmt|
      value = stmt.value
      fact = BreakTransfer.exit_fact(value,fn)
      fact ||= guarded_jump(value,fn) if nonlocal
      next unless fact
      jumps[value.block] = fact
    end
    incidental_blocks = []
    if incidental
      nodes.grep(Prism::BlockNode).each do |block|
        next if jumps.key?(block)
        next if block.breadth_first_search { |n| Prism::ReturnNode === n || Prism::BreakNode === n }
        incidental_blocks << block.location.start_offset
      end
    end
    return if nodes.any? do |n|
      next false if jumps.key?(n)
      next false if Prism::BlockNode === n && incidental_blocks.include?(n.location.start_offset)
      next false if Prism::BreakNode === n && jumps.values.any? { _1[:origin] == n.location.start_offset }
      !n.equal?(fn) && %i[def_node block_node lambda_node begin_node yield_node rescue_modifier_node
        break_node ensure_node retry_node].include?(n.type)
    end
    paths = [*nodes.grep(Prism::ReturnNode),fn.body.body.last].uniq.flat_map { |n| leaves(n,row,sites) or return }.uniq
    return unless paths.any? { _1[:site] }
    types = paths.flat_map { _1[:types] }.uniq
    RBS::Parser.parse_type(types.join(" | "),require_eof:true)
    row.except(:fn).merge(incidental_blocks:,paths:,types:,jumps:jumps.values,verified:false)
  end
end
