require "json"
raise unless ARGV.size == 2
reports = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before,after,restored = rows.select { _1["calls"] }
  raise unless before["calls"] == restored["calls"] && before["diagnostics"] == restored["diagnostics"]
  raise unless restored["text"] == rows.first["raw"] && after["failed"].empty?
  sites = ->(r) { r["calls"].map { _1.values_at("line","name","kind","reached") } }
  old,now = [before,after].map(&sites)
  raise unless old.map { _1.take(2) } == now.map { _1.take(2) }
  changed = old.zip(now).reject { |x,y| x == y }
  bodies = after["results"].to_h { _1.values_at("name","body") }
  raise unless bodies.values_at("first_page","advance") == ["::Integer","::Integer"]
  raise unless before["diagnostics"].map(&:first) == [9,21] && after["diagnostics"].map(&:first) == [9]
  raise unless before["diagnostics"].first.last.include?("`-`") && after["diagnostics"].first.last.include?("`-`")
  p [file,changed,old.map { _1[2] }.tally,now.map { _1[2] }.tally,after["diagnostics"]]
  [changed,bodies,after["text"]]
end
raise unless reports.uniq.one?
raise "dispatch changed" unless reports.first.first.all? { |old,now| old[2] != "typed" && now[2] == "typed" }
ARGV.each do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  closed = rows.find { _1.key?("closed") }&.fetch("closed")
  next unless closed
  raise unless closed["proofs"].map { _1["method"] }.sort == %w[advance first_page]
  raise unless closed["text"] == reports.first.last
  raise unless closed["text"].include?("def self.cold: () ?{ (?) -> untyped } -> untyped")
end
