# frozen_string_literal: true
require_relative "normal_tail_graph"
require_relative "exit_slice"
require_relative "normal_inputs"
require_relative "controller_literals"

module TailOrigins
  module_function
  def value(node)
    if Prism::TrueNode === node || Prism::FalseNode === node
      node.slice
    elsif Prism::FloatNode === node
      "::Float"
    else
      ControllerLiterals.literal(node)
    end
  end

  def derive(row)
    fn = row[:fn]
    return unless Prism::StatementsNode === fn.body
    return if fn.parameters&.breadth_first_search { |n| Prism::ReturnNode === n }
    exits,tail = ExitSlice.exits(fn.body)
    return unless tail
    leaves = if (type = value(tail))
      [{types:[type],literal:tail.location.start_offset}]
    else
      NormalInputs.exits(tail,{})
    end
    return unless leaves
    types = (exits.map(&:last) + leaves.flat_map { _1[:types] }).uniq
    RBS::Parser.parse_type(types.join(" | "),require_eof:true)
    row.except(:fn).merge(exits:,leaves:,types:,verified:false)
  end

  def seeds(rows,getters)
    result = rows.filter_map { |key,row| [key,derive(row)] }.to_h.compact
    getters.each do |key,proof|
      result[key] = rows.fetch(key).except(:fn).merge(types:["::#{proof[:model]}"],proof:,verified:false)
    end
    result
  end
end
