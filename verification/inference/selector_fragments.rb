# frozen_string_literal: true
require "prism"

module SelectorFragments
  module_function

  # A nil part can consume any byte string, including the empty one.
  # Consecutive literals have no gap. Reserve the required suffix before
  # placing interior runs greedily at their earliest possible positions.
  def fragments(node)
    return unless Prism::InterpolatedStringNode === node || Prism::InterpolatedSymbolNode === node
    node.parts.map { Prism::StringNode === _1 ? _1.unescaped.b : nil }
  end

  def possible?(parts,name)
    return true unless parts
    runs = ["".b]
    parts.each do |part|
      if part
        runs.last << part.b
      else
        runs << "".b
      end
    end
    text = name.b
    return text == runs.first if runs.one?
    prefix = runs.shift
    suffix = runs.pop
    return false unless text.start_with?(prefix) && text.end_with?(suffix)
    at = prefix.bytesize
    limit = text.bytesize - suffix.bytesize
    return false if at > limit
    runs.each do |run|
      found = text.index(run,at) or return false
      at = found + run.bytesize
      return false if at > limit
    end
    true
  end
end
