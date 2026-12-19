# frozen_string_literal: true
require "prism"
require "rbs"

module NegativeCount
  module_function

  # Instantiate the core rule only for negative counts in the source.
  # Other overloads stay available. No inference about the receiver here.
  def render(source)
    tree = Prism.parse(source)
    raise unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    pairs = nodes.grep(Prism::CallNode).filter_map do |call|
      next unless [:first,:last].include?(call.name) && call.arguments&.arguments&.one?
      n = call.arguments.arguments.first
      next unless Prism::IntegerNode === n && n.value.negative?
      [call.name,n.value]
    end
    return "" if pairs.empty?
    lines = pairs.uniq.sort.group_by(&:first).map do |op,list|
      types = list.map { |_,n| "(#{n}) -> bot" }
      "  def #{op}: #{types.join(' | ')} | ..."
    end
    signature = "\nclass Array[unchecked out E]\n#{lines.join("\n")}\nend\n"
    RBS::Parser.parse_signature(signature)
    signature
  end
end
if $PROGRAM_NAME == __FILE__
  print NegativeCount.render(File.read(ARGV.fetch(0)))
end
