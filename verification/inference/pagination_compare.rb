require "json"
raise unless ARGV.size == 2
samples = ARGV.map do |file|
  raw,before,live,row = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  after = row.fetch("after")
  proof = row.fetch("proof")
  raise unless proof["normal"] == "::Array[::Order]" && proof["raises"].map(&:last) == ["::NoMethodError"]
  raise unless proof["facts"]["boot"] == raw["boot"] && live["columns"].include?("status")
  raise unless before["failed"].empty? && after["failed"].empty?
  raise unless before["diagnostics"] == after["diagnostics"] && before["diagnostics"].map(&:first) == [9]
  sites = ->(r) { r["calls"].map { _1.values_at("line","name","kind","reached") } }
  raise unless sites.call(before) == sites.call(after)
  raise unless row["text"].include?("@orders: ::Array[::Order]?")
  p [file,before["calls"].map { _1["kind"] }.tally]
  [raw["raw"],row["text"]]
end
raise unless samples.uniq.one?
ARGV.each do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  next unless rows.last.key?("relation")
  r = rows.last.fetch("relation")
  b = rows.fetch(1)
  raise unless r["failed"].empty? && r["diagnostics"] == b["diagnostics"]
  raise unless r["calls"].size == b["calls"].size
  changes = b["calls"].zip(r["calls"]).filter_map do |x,y|
    raise unless x.values_at("name","line") == y.values_at("name","line")
    next if x.values_at("reached","kind") == y.values_at("reached","kind")
    raise unless x["kind"] == "untyped" && y["kind"] == "typed"
    y["name"]
  end
  raise unless changes == %w[offset to_a]
end
