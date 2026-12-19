require "json"
raise unless ARGV.size == 2
pairs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before = rows.fetch(1)
  get = ->(key) { rows.find { _1.key?(key) }.fetch(key) }
  raise unless before == get["restored"]
  raise unless get["proof"]["patches"].size == 2
  raise unless get["candidate"].include?("@wrapped: bool?") && get["candidate"].include?("def wrapped: () ?{ (?) -> untyped } -> bool?")
  locs = ->(r) { r.fetch("calls").map { _1.values_at("line","name") } }
  variants = [before,get["normalized"],get["original"],get["partial"]]
  raise unless variants.map(&locs).uniq.one? && variants.all? { _1["failed"].empty? }
  raise unless variants.map { _1["diagnostics"].map(&:first) } == [[15],[],[6,11],[15]]
  raise unless before["diagnostics"] == get["partial"]["diagnostics"] && before["calls"] == get["partial"]["calls"]
  p [file,variants.map { |v| v["calls"].map { _1["kind"] }.tally }]
  [get["raw"],get["retained"],get["candidate"]]
end
raise unless pairs.uniq.one?
