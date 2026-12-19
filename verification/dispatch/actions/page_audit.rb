require "set"
require "json"
run,overlay = ARGV
ledger = JSON.parse(File.read(overlay+".json"))["ledger"]
expected = ledger.flat_map { |r| r["origins"].map { |o| [r["path"],o["line"],r["name"],r["tuple"]] } }
old,now = %w[before after].map do |phase|
  files = JSON.parse(File.read("#{run}/#{phase}.json"))["files"]
  raise unless files.select { _1["kind"]=="ruby" }.all? { _1["status"]=="typed" }
  calls = files.flat_map { |f| Array(f["calls"]).map { |c| [[f["path"],c["start"],c["end"],c["method_name"]],c] } }
  raise unless calls.to_h.size == calls.size
  [files.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"],d["header"]] } }.tally,calls.to_h]
end
raise unless old.first == now.first && old.last.keys.to_set == now.last.keys.to_set
changes = old.last.filter_map do |k,a|
  b = now.last.fetch(k)
  raise if a["kind"] == "typed" && (b["kind"] != "typed" || a["method_decls"] != b["method_decls"])
  next if a["return_type"] == b["return_type"] || a["return_type"] == "untyped"
  raise unless a["return_type"] == "::Array[untyped]"
  [k.first,k[1]["line"],k.last,b["return_type"]]
end
raise unless changes.tally == expected.tally
p [run,old.last.size,changes.size]
