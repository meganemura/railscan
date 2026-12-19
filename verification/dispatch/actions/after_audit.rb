require "json"
prior,run,ledger=ARGV
row=JSON.parse(File.read(ledger)).fetch("result").fetch(0)
old,now=[prior,run].map do |dir|
  files=JSON.parse(File.read("#{dir}/after.json")).fetch("files")
  calls=files.flat_map { |f| Array(f["calls"]).map { |c| [[f["path"],c["start"],c["end"],c["method_name"]],c] } }
  raise unless calls.to_h.size==calls.size
  [files.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"],d["header"]] } }.tally,calls.to_h]
end
raise unless old.first==now.first && old.last.keys.sort_by(&:inspect)==now.last.keys.sort_by(&:inspect)
changes=old.last.filter_map do |key,c|
  other=now.last.fetch(key)
  raise if c["kind"]=="typed" && (other["kind"]!="typed" || c["method_decls"]!=other["method_decls"])
  a,b=[c,other].map { _1["return_type"] }
  next if a==b || a=="untyped"
  if key.last==row["name"]
    raise unless a=="(::Array[::Story] | ::Array[untyped] | nil)" && b=="(::Array[::Story] | nil)"
  else
    raise unless key.last=="each" && key.first==row["path"] && a=="(::Array[::Story] | ::Array[untyped])" && b=="::Array[::Story]"
  end
  key.first
end
raise unless changes.tally==(row["proof"]["calls"].map { _1["path"] }+[row["path"]]).tally
p changes
