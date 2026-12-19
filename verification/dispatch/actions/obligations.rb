# Export exact missing positions for a format-contract producer. A row
# is an obligation, never evidence that any particular branch is selected.
require "json"
require "prism"
require "digest"
root,out = ARGV
report = JSON.parse(File.read("#{out}/report.json"))
rows = report.fetch("rows")
counts = rows.map { _1.values_at("owner","name") }.tally
obligations = rows.filter_map do |r|
  next if r["unsupported"] || r["type"] || r["apis"].empty? || counts.fetch(r.values_at("owner","name")) != 1
  src = File.binread(File.join(root,r["path"]))
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  tree = Prism.parse(src)
  raise unless tree.success?
  node = tree.value.breadth_first_search { _1.is_a?(Prism::DefNode) && _1.name_loc.start_offset == r["byte"] }
  raise unless node && node.name.to_s == r["name"]
  missing = []
  residual = []
  (r["exits"] || []).each do |v|
    next if v["kind"] == "raise"
    if v["type"]
      residual << v["type"]
      next
    end
    where = node.breadth_first_search { _1.location.start_offset == v["offset"] && (Prism::CallNode === _1 || Prism::ReturnNode === _1) }
    where = where.arguments&.arguments&.first if Prism::ReturnNode === where
    if Prism::CallNode === where && !where.receiver && where.name == :respond_to && Prism::BlockNode === where.block
      missing << {call:where.name,span:[where.location.start_offset,where.location.end_offset],line:where.location.start_line}
    else
      missing << {call:nil,offset:v["offset"]}
    end
  end
  next unless missing.any? { _1[:call] }
  r.slice("path","sha","byte","owner","name","without_render").merge(
    residual:residual.uniq.sort,missing:missing.uniq,only_format:missing.all? { _1[:call] },accepted:false)
end
File.write("#{out}/formats.jsonl",obligations.map { JSON.generate(_1)+"\n" }.join)
p [obligations.size,obligations.count { _1[:only_format] },obligations.map { _1[:residual] }.tally]
