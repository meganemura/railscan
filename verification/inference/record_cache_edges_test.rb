require_relative "record_cache_edges"
root,ledger = ARGV
row = JSON.parse(File.read(ledger))["evidence"].find { _1.dig("origin","document_flow") && _1.dig("origin","record") }
flow = row["origin"]["document_flow"]
src = File.read(File.join(root,flow["path"]))
raise unless RecordCacheEdges.match(src,flow,row).keys==[851000,851001,851002]
[
  ["hosts.empty? ||","hosts.empty? &&"],
  ["hosts.first","hosts[1]"],
  ["filter_map","map"],
  ["new(**attributes)","new(**other)"],
  ["entries, build(entries)","entries, external"],
  ["resolved = @resolution =","resolved = @other ="],
  ["unless resolved&.source","if resolved&.source"],
  ["def resolution","def reset; @resolution = other; end; def resolution"],
  ["Struct.new(:source, :entries, :providers)","Struct.new(:providers, :entries, :source)"]
].each do |a,b|
  altered = src.sub(a,b)
  raise a if src==altered || RecordCacheEdges.match(altered,flow,row)
end
