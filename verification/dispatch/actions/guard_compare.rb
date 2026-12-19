require "json"
base,probe,proof=ARGV
ledger=JSON.parse(File.read(proof))
files=[base,probe].map { |dir| JSON.parse(File.read("#{dir}/after.json"))["files"] }
diag=files.map { |fs| fs.flat_map { |f| f["diagnostics"].map { |d| [f["path"],d["start"],d["code"],d["header"]] } }.tally }
raise unless diag.first==diag.last
a,b=files.map do |fs|
  rows=fs.flat_map do |file|
    Array(file["calls"]).map { |c| [[file["path"],c["start"],c["end"],c["method_name"]],c] }
  end
  raise unless rows.size==rows.to_h.size
  rows.to_h
end
extras=b.keys-a.keys
post=ledger["rows"].all? { _1["insert"].start_with?("; return unless ") }
raise unless (a.keys-b.keys).empty? && extras.size==(post ? 0 : ledger["rows"].size) &&
  extras.all? { |k| k.first==ledger["path"] && k.last=="!" && ledger["rows"].any? { _1["guard_line"]==k[1]["line"] } }
changed=a.filter_map do |key,old|
  now=b.fetch(key)
  raise key.inspect if old["kind"]=="typed" && (now["kind"]!="typed" || now["method_decls"]!=old["method_decls"])
  next if old["return_type"]==now["return_type"]
  [key.first,key[1]["line"],key.last,old["return_type"],now["return_type"]]
end
p [a.size,b.size,extras.size,changed.size]
p changed.reject { _1[3]=="untyped" }.take(5)
raise "changed existing type" if post && changed.any? { _1[3]!="untyped" }
