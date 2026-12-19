# frozen_string_literal: true
require_relative "group_filters"
module GroupTap
  module_function

  def zero?(arg)
    Prism::IntegerNode === arg && arg.value.zero?
  end

  def default_only?(block)
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
    op = block.body.body.first
    return unless CountRegion.ordinary?(op) && op.attribute_write? && op.name == :default= &&
      op.arguments&.arguments&.one? && zero?(op.arguments.arguments.first)
    p = block.parameters
    return Prism::ItLocalVariableReadNode === op.receiver if Prism::ItParametersNode === p
    return unless Prism::BlockParametersNode === p && p.locals.empty?
    args = p.parameters&.compact_child_nodes
    args&.one? && Prism::RequiredParameterNode === args.first &&
      Prism::LocalVariableReadNode === op.receiver && op.receiver.depth.zero? && op.receiver.name == args.first.name
  end

  def empty_exit?(stmt)
    return unless Prism::IfNode === stmt && !stmt.subsequent && stmt.statements&.body&.one?
    return if stmt.predicate.breadth_first_search { |n| [:return_node,:block_node,:break_node,:begin_node,:lambda_node].include?(n.type) }
    ret = stmt.statements.body.first
    return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
    expr = ret.arguments.arguments.first
    CountRegion.ordinary?(expr) && expr.name == :new && expr.receiver&.slice == "Hash" &&
      expr.arguments&.arguments&.one? && zero?(expr.arguments.arguments.first)
  end

  def solve(rows,models,positions,inputs={},accepted: {})
    state = {}
    proof = []
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name != :initialize
      next unless row[:types]&.last == "untyped" || (accepted.key?(row[:key]) && accepted[row[:key]] == row[:types]&.last)
      body = row[:node].body
      next unless Prism::StatementsNode === body && body.body[0...-1].all? { empty_exit?(_1) }
      op = body.body.last
      next unless Prism::CallNode === op && op.name == :tap && !op.arguments && !op.safe_navigation? && default_only?(op.block)
      count = op.receiver
      next unless CountRegion.ordinary?(count) && count.name == :count && !count.arguments
      group = count.receiver
      next unless CountRegion.ordinary?(group) && group.name == :group && group.arguments&.arguments&.one?
      col = group.arguments.arguments.first
      next unless Prism::SymbolNode === col
      model,filters = GroupFilters.origin(group,row[:path],positions)
      hits = models.select { _1["name"] == model }
      next unless hits.one?
      next if Array(hits.first['associations']).any? { _1['name'] == col.unescaped }
      attr = hits.first.fetch("attributes").select { _1["name"] == col.unescaped }
      next unless attr.one?
      field = attr.first
      next unless filters && [true,false].include?(field["null"])
      decoder = nil
      if field["reads"] == "::Integer" && field["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
        element = field["null"] ? "::Integer?" : "::Integer"
      elsif field["reads"].nil? && field["type"].to_s.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        decoder = ["::#{field['type']}",:return,:deserialize]
        element = inputs[decoder]
        next unless element&.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\?\z/)
        defs = rows.select { _1[:key] == [decoder.first,:instance,:deserialize] }
        next unless defs.one? && defs.first[:params].one?
      else
        next
      end
      key = [owner,:return,name]
      state[key] = "::Hash[#{element}, ::Integer]"
      proof << {key:,source:row.values_at(:key,:sha,:path,:site),column:field,model:,filters:,site:group.location.start_offset,
        tap:op.block.slice,early:body.body[0...-1].map(&:slice),
        requires:"standard where/where.not preserve the model and grouping, standard single-column group.count on ungrouped model with ordinary integer decoding, no default grouping or custom select, Hash.new(0), Kernel.tap and Hash#default=; revoke on scope, schema, dispatch or block change"}
      proof.last.merge!(decoder:,element:,requires:"standard where/where.not preserve the model and grouping, standard single-column group.count on ungrouped model with ordinary integer decoding or exact boot attribute deserialize on all keys, no alternate adapter conversion, no default grouping or custom select, Hash.new(0), Kernel.tap and Hash#default=; revoke on scope, schema, dispatch or block change") if decoder
    end
    [state,proof]
  end
end
