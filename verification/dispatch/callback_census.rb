# Counts explicit block argument syntax, with no claim about dispatch.
require "prism"
counts = Hash.new(0)
ARGV.sort.each do |path|
  counts[:files] += 1
  result = Prism.parse_file(path)
  unless result.success?
    counts[:parse_errors] += 1
    next
  end
  nodes = [result.value]
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    next unless Prism::BlockArgumentNode === n
    counts[:block_arguments] += 1
    if Prism::SymbolNode === n.expression
      counts[:literal_symbol] += 1
      counts[:permit] += 1 if n.expression.unescaped == "permit"
    end
  end
end
p counts
