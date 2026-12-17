# frozen_string_literal: true
# Candidate crosswalk only. The independent ⑤ inventory owns the denominator.
require File.expand_path("verification/derive/inventory")
root,out,checker = ARGV
dirs = %w[control combined].map do |mode|
  Dir["#{out}/#{checker}-#{mode}/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
end
left,right = dirs.map { JSON.parse(File.read(_1)) }
raise "unstable snapshot" unless [left,right].all? { _1.fetch("state") == _1.fetch("updated") }
raise "population changed" unless left["checked"] == right["checked"] && left["facts_sha"] == right["facts_sha"]
base,after = dirs.map { Inventory.index(File.join(File.dirname(_1),"sig")) }
paths = (left.fetch("checked").keys + Dir.chdir(root) { Dir["{app,extras,lib}/**/*.rb"] }).uniq.sort
rows = paths.flat_map do |path|
  raw = File.binread(File.join(root,path))
  sha = Digest::SHA256.hexdigest(raw)
  checked = left["checked"][path]
  raise path if checked && checked != sha
  ast = Prism.parse(raw)
  raise path unless ast.success?
  defs = []
  Inventory.walk(ast.value,"",defs)
  defs.map do |r|
    node = r[:node]
    params = (node.parameters&.compact_child_nodes || []).map.with_index do |p,i|
      {index:i,kind:p.type,name:p.respond_to?(:name) ? p.name : nil,offset:p.location.start_offset}
    end
    key = r[:key]
    signatures = [base,after].map { |idx| idx[key].map { |_,m| m.location.source } }
    {path:,sha:,checked:!!checked,owner:key.first,singleton:key[1] == :singleton,name:key.last,
      site:r[:site],params:,before:signatures.first,after:signatures.last}
  end
end
counts = rows.map { _1.values_at(:owner,:singleton,:name) }.tally
rows.each do |r|
  r[:hold] = if !r[:checked] then "unchecked"
             elsif counts[r.values_at(:owner,:singleton,:name)] != 1 then "duplicate definition"
             elsif r[:before].empty? then "missing declaration"
             elsif r[:before].size != 1 || r[:after].size != 1 then "multiple declarations"
             end
end
File.open("#{out}/#{checker}-rows.json","wx") do |f|
  f.write(JSON.pretty_generate({verified:false,checked:left["checked"],facts:left["facts_sha"],rows:rows}))
end
