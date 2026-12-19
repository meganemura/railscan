# frozen_string_literal: true
require_relative "action_results"

# Record the RHS value at a particular write, not a class-wide invariant.
module ModelWrites
  module_function
  def infer(row,node,models,constructors)
    return unless Prism::InstanceVariableWriteNode === node
    call = node.value
    return unless Prism::CallNode === call && Prism::ConstantReadNode === call.receiver &&
      !call.safe_navigation? && !call.block
    model = call.receiver.name.to_s
    args = call.arguments&.arguments.to_a
    return if args.any? { |a| %i[splat_node forwarding_arguments_node].include?(a.type) }
    case call.name
    when :new
      if models.include?(model)
        return unless args.empty? || (args.one? && %i[keyword_hash_node hash_node].include?(args.first.type))
        assumption = "ordinary AR construction, hash attributes, no array construction"
      else
        init = constructors[model] or return
        assumption = "standard Class#new and allocation"
      end
    when :find_by,:find_by!,:find_or_initialize_by
      return unless models.include?(model) && args.one? && Prism::KeywordHashNode === args.first
      assumption = "standard AR single-record query with hash conditions"
    else return
    end
    types = ["::#{model}"]
    types << "nil" if call.name == :find_by
    row.except(:fn).merge(field:node.name,offset:node.location.start_offset,
      site:NormalTailGraph.site(row,call),types:,init:,verified:false,
      assumes:[assumption,"exact constant and dispatch on normal completion"])
  end

  def solve(rows,models,contracts)
    _,_,before = ActionResults.extend_results(rows,models,contracts)
    constructors = rows.filter_map do |(owner,kind,name),row|
      next unless kind == :instance && name == :initialize && !rows.key?([owner,:singleton,:new])
      [owner,row.except(:fn)]
    end.to_h
    seeds = {}
    writes = []
    rows.each do |key,row|
      fn = row[:fn]
      next unless Prism::StatementsNode === fn.body
      fn.body.body.each do |stmt|
        proof = infer(row,stmt,models,constructors) or next
        writes << proof
        next unless stmt == fn.body.body.last && key.last != :initialize
        next if fn.breadth_first_search { |n| Prism::ReturnNode === n }
        seeds[key] = proof
      end
    end
    raise unless (before.keys & seeds.keys).empty?
    _,links = MemoTailDispatch.build(rows,models:,closed:rows.keys.map(&:first).uniq,boot:"source hypothesis")
    [before,writes,NormalTailGraph.solve(rows,links,seeds:before.merge(seeds))]
  end
end
