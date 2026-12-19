# frozen_string_literal: true
require_relative "break_transfer"

# Slice a final local read backwards through straight-line assignments.
# An unknown earlier value is immaterial once its name is no longer live.
module ReplacementSlice
  module_function
  def derive(fn)
    return unless Prism::StatementsNode === fn.body
    *prefix,read = fn.body.body
    return unless Prism::LocalVariableReadNode === read && read.depth.zero?
    return if fn.body.breadth_first_search { |n| Prism::ReturnNode === n }
    edges = []
    prefix.reverse_each do |stmt|
      return unless Prism::LocalVariableWriteNode === stmt && stmt.depth.zero?
      value = stmt.value
      if stmt.name != read.name
        return unless BreakTransfer.literal(value) || Prism::LocalVariableReadNode === value
        next
      end
      edges << [read.location.start_offset,stmt.location.start_offset,value.location.start_offset]
      type = BreakTransfer.literal(value)
      if type
        return {type:,edges:,digest:Digest::SHA256.hexdigest(fn.slice),verified:false,
          requires:"ordinary fresh literals and local reads, no reflective changes or concurrent captured writes"}
      end
      return unless Prism::LocalVariableReadNode === value && value.depth.zero?
      read = value
    end
    nil
  end
end
