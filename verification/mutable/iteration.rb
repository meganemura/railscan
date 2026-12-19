# frozen_string_literal: true

require "set"
require_relative "each_certificate"
require_relative "select_bound"

Step = Data.define(:write, :target, :control)
Choice = Data.define(:step, :truthy)
# One fixed overwrite, shift or clear at the first yield, then keep.
[[:overwrite, :foreign], [:shift], [:clear], [:replace, :foreign], [:append, :foreign]].each do |op|
  input = [:token, :token]
  graph = [[Choice.new(Step.new(op, 1, :normal), true)],
           [Choice.new(Step.new([:keep], 1, :normal), true)]]
  trace = SelectBound.run([input], graph)
  text, status = EachCertificate.check([input], graph, trace.fetch(:table), trace)
  raise text unless status.success?
  %i[each select find].each do |method|
    array = input.dup
    yielded = []
    result = array.public_send(method) do |x|
      yielded << x
      if yielded.one?
        case op.first
        when :overwrite then array[0] = :foreign
        when :shift then array.shift
        when :clear then array.clear
        when :replace then array.replace([:foreign])
        when :append then array << :foreign
        else raise "unknown operation"
        end
      end
      true
    end
    raise "yield bound" unless yielded.to_set.subset?(trace.fetch(:yielded))
    case method
    when :each then raise "identity" unless result.equal?(array)
    when :find then raise "find hit" unless result.equal?(:token)
    when :select then raise "select bound" unless result.to_set.subset?(trace.fetch(:selected))
    end
    p [op.first, method, yielded, result]
  end
end
