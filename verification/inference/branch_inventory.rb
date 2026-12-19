# frozen_string_literal: true
# Rank branch patterns by their normal leaves. Names are not proofs.
require "json"
require "digest"
require "prism"
root = ARGV.fetch(0)
rows = JSON.parse(File.read(ARGV.fetch(1))).fetch("positions")
rows.select { %w[if_node unless_node].include?(_1.fetch("shape")) }.each do |row|
  tree = Prism.parse_file(File.join(root,row.fetch("path")))
  queue = [tree.value]
  queue.each { queue.concat(_1.compact_child_nodes) }
  node = queue.grep(Prism::DefNode).find { _1.location.start_line == row["line"] && _1.name.to_s == row["definition"] }
  raise "stale" unless node && Digest::SHA256.hexdigest(node.slice) == row["source"]
  pending = [node.body]
  leaves = []
  keywords = []
  until pending.empty?
    item = pending.shift
    case item
    when Prism::StatementsNode then pending << item.body.last
    when Prism::IfNode then pending.concat([item.statements,item.subsequent])
    when Prism::UnlessNode then pending.concat([item.statements,item.else_clause])
    when Prism::ElseNode then pending << item.statements
    when nil,Prism::NilNode then leaves << "nil"
    when Prism::CallNode
      keywords << item.location.start_line if item.arguments&.arguments&.any? { Prism::KeywordHashNode === _1 }
      leaves << (item.block ? "block" : item.receiver ? "explicit" : item.name.to_s)
    else leaves << item.type.to_s
    end
  end
  puts JSON.generate(row.merge(leaves:,keywords:))
end
