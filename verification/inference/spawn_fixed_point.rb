# frozen_string_literal: true
require_relative "spawn_paths"
require_relative "count_scope_graph"

module SpawnFixedPoint
  module_function
  def derive(op,row,models,templates,known,scopes)
    return unless Prism::CallNode === op && !op.safe_navigation? && !op.attribute_write?
    direct = SpawnPaths.trace(op,row,models,templates)
    return direct if direct
    site = NormalTailGraph.site(row,op)
    if !op.receiver || Prism::ConstantReadNode === op.receiver
      return if op.block
      key = op.receiver ? [op.receiver.name.to_s,:singleton,op.name] : [*row[:key].take(2),op.name]
      prior = known[key] or return
      return unless prior[:relation]
      return {site:,model:prior[:relation],dependency:key}
    end
    prior = derive(op.receiver,row,models,templates,known,scopes) or return
    return if prior[:output]
    args = op.arguments&.arguments.to_a
    return if args.any? { |a| %i[splat_node forwarding_arguments_node].include?(a.type) }
    model = prior[:model]
    edge = {prior:,site:,model:}
    if prior[:where_chain]
      return edge.merge(rule: :not) if op.name == :not && args.one? && !op.block
      return
    end
    if op.block
      return unless op.name == :select && args.empty? && Prism::BlockNode === op.block
      return edge.merge(output:"::Array[::#{model}]",rule: :filter)
    end
    if templates.key?(op.name)
      edge.merge(template:templates[op.name])
    elsif op.name == :where
      edge.merge(where_chain:args.empty?)
    elsif op.name == :load && args.empty?
      edge.merge(rule: :load)
    elsif %i[first last].include?(op.name) && args.empty?
      edge.merge(output:"::#{model}?",rule:op.name)
    elsif %i[to_a to_ary].include?(op.name) && args.empty?
      edge.merge(output:"::Array[::#{model}]",rule:op.name)
    else
      defs = scopes.fetch([model,op.name.to_s],[])
      return unless defs.one?
      expr,loc,formal = defs.first
      return unless args.size == (formal ? 1 : 0) && ScopeBranches.plain?(expr)
      edge.merge(scope:loc,formal:)
    end
  end

  def solve(rows,models,templates,scopes)
    known = {}
    rounds = []
    loop do
      additions = {}
      rows.except(*known.keys).each do |key,row|
        fn = row[:fn]
        next unless Prism::StatementsNode === fn.body
        nodes = [fn]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        next if nodes.any? { |n| %i[break_node ensure_node begin_node rescue_modifier_node].include?(n.type) }
        exits = nodes.grep(Prism::ReturnNode).map { |n| n.arguments.arguments.first if n.arguments&.arguments&.one? }
        exits << fn.body.body.last
        proofs = exits.map { |op| derive(op,row,models,templates,known,scopes) }
        next if proofs.any? { |p| !p || p[:where_chain] }
        models_out = proofs.map { _1[:model] }.uniq
        out = proofs.map { _1[:output] }.uniq
        next unless models_out.size == 1 && out.size == 1
        relation = out.first ? nil : models_out.first
        type = out.first || "::#{relation}::ActiveRecord_Relation"
        additions[key] = row.except(:fn).merge(proofs:,types:[type],relation:out.first ? nil : relation,
          verified:false,requires:"exact dispatch, valid generated relation and scope, no hidden exit or proxy")
      end
      break if additions.empty?
      rounds << additions.keys
      known.merge!(additions)
    end
    [known,rounds]
  end
end
