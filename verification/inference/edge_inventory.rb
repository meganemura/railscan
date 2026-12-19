# frozen_string_literal: true
# Inventory only. Never count a syntactic match as a derived slot.
require_relative "identity_exit"
require "prism"
require "json"
require "digest"

files = Dir.glob("app/**/*.rb",base:ARGV.fetch(0)).sort
defs = files.flat_map do |path|
  tree = Prism.parse_file(File.join(ARGV.first,path))
  raise path unless tree.success?
  nodes = [tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::DefNode).map { [path,_1] }
end
identity = defs.filter_map do |path,node|
  next if node.receiver
  params = node.parameters
  next unless params&.compact_child_nodes&.one? && Prism::RequiredParameterNode === params.requireds.first
  next unless Prism::StatementsNode === node.body && node.body.body.one?
  expr = node.body.body.first
  value = Prism::InstanceVariableWriteNode === expr ? expr.value : expr
  node.name if IdentityExit.same?(value,params.requireds.first.name)
end
rows = defs.map do |path,node|
  tail = node.body.body.last if Prism::StatementsNode === node.body
  shape = if Prism::CallNode === tail
    if tail.block
      "block"
    elsif tail.receiver
      "explicit"
    elsif tail.arguments&.arguments&.one? && identity.include?(tail.name)
      "possible identity"
    else
      "implicit"
    end
  else
    tail&.type || "other"
  end
  {path:,line:node.location.start_line,definition:node.name,source:Digest::SHA256.hexdigest(node.slice),
    shape:,selector:Prism::CallNode === tail ? tail.name : nil}
end
puts JSON.generate(files:files.size,definitions:defs.size,identity:identity.size,shapes:rows.map { _1[:shape] }.tally,
  calls:rows.map { _1[:selector] }.compact.tally.sort_by { |k,v| [-v,k] }.first(12),positions:rows)
