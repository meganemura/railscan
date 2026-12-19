# frozen_string_literal: true
# Source triage only. A method name without a same-boot dispatch proof
# is not an application result. Contract names identify work to inspect.
require_relative "exit_slice"
require "digest"
root,contracts = ARGV
rows = JSON.parse(File.read(contracts)).fetch("contracts").flat_map { _1.fetch("typed",[]) }
heads = rows.filter_map do |r|
  m = /\A\(\) -> ::([A-Z]\w*(?:::[A-Z]\w*)*)\z/.match(r["type"].to_s)
  [r.fetch("name"),m[1]] if m
end
pairs = heads.flat_map do |name,owner|
  rows.filter_map { |r| [name,r["name"]] if r["owner"] == owner }
end
Dir.glob("app/{controllers,models,helpers}/**/*.rb",base:root).sort.each do |path|
  tree = Prism.parse_file(File.join(root,path))
  raise path unless tree.success?
  nodes = [tree.value]
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    next unless Prism::DefNode === n && !n.receiver
    returns,tail = ExitSlice.exits(n.body)
    next unless Prism::CallNode === tail && !tail.block && !tail.safe_navigation?
    getter = tail.receiver
    next unless Prism::CallNode === getter && !getter.receiver && !getter.arguments && !getter.block
    edge = [getter.name.to_s,tail.name.to_s]
    next unless pairs.include?(edge)
    puts JSON.generate(path:,line:n.location.start_line,method:n.name,source:Digest::SHA256.hexdigest(n.slice),
                       edge:,returns:,status:"dispatch and type pending")
  end
end
