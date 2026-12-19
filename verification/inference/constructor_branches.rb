# frozen_string_literal: true
module ConstructorBranches
  module_function

  def hit(positions,row,node,name,decl)
    loc = node.location
    sites = positions.select do |(path,start,finish,method),*|
      path == row[:path] && method == name &&
        start.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
        finish.values_at("line","column") == [loc.end_line,loc.end_character_column]
    end
    sites.first if sites.one? && sites.first[1..2] == ["typed",[decl]]
  end

  def derive(row,positions)
    owner,kind,name = row[:key]
    return unless kind == :instance && name != :initialize && row[:types]&.last == "untyped"
    body = row[:node].body
    return unless Prism::StatementsNode === body && body.body.one?
    root = body.body.first
    arms = []
    case root
    when Prism::CaseNode
      return unless Prism::LocalVariableReadNode === root.predicate
      root.conditions.each do |arm|
        return unless arm.conditions.one? && Prism::ConstantReadNode === arm.conditions.first
        arms << [arm.statements,arm.conditions.first]
      end
      arms << [root.else_clause&.statements,nil]
    when Prism::IfNode
      return unless Prism::ElseNode === root.subsequent
      arms = [[root.statements,nil],[root.subsequent.statements,nil]]
    else
      return
    end
    nodes = [root]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| [:return_node,:break_node,:next_node,:block_node,:lambda_node,:def_node,:yield_node,:begin_node].include?(n.type) }
    evidence = []
    via_guard = []
    targets = []
    nil_exit = false
    arms.each do |statements,guard|
      return if statements && !statements.body.one?
      value = statements&.body&.first
      if !value || Prism::NilNode === value
        nil_exit = true
      elsif guard && Prism::LocalVariableReadNode === value && value.name == root.predicate.name
        check = hit(positions,row,guard,"===","::Module#===")
        return unless check
        evidence << check
        via_guard << guard.name
      elsif CountRegion.ordinary?(value) && value.name == :new && Prism::ConstantReadNode === value.receiver
        type = "::#{value.receiver.name}"
        site = hit(positions,row,value,"new","#{type}.new")
        return unless site && site.last == type
        evidence << site
        targets << value.receiver.name
      else
        return
      end
    end
    return unless targets.uniq.one? && (via_guard - targets).empty?
    type = "::#{targets.first}"
    [[owner,:return,name],nil_exit ? "#{type}?" : type,{source:row.values_at(:key,:path,:site,:sha),nil_exit:,via_guard:,evidence:,
      requires:"stable lexical constant shared by constructor and guard, standard Module#===, no hidden rebinding; recheck source and dispatch"}]
  end

  def solve(rows,positions)
    state = {}
    proof = []
    rows.each do |row|
      key,type,origin = derive(row,positions)
      next unless key
      state[key] = type
      proof << origin
    end
    [state,proof]
  end
end
