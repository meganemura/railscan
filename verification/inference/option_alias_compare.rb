require "json"
require "rbs"
raise unless ARGV.size == 2
outputs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  proofs = rows.take(2).map { _1.fetch("proof") }
  raise unless proofs.map { _1.fetch("origins").size } == [1,2]
  raise unless proofs.map { _1.fetch("type") } == [":articles",":age | :votes"]
  before,after,reopened = rows.drop(2)
  raise unless before == reopened && before["failed"].empty? && after["failed"].empty?
  added = after["diagnostics"]-before["diagnostics"]
  removed = before["diagnostics"]-after["diagnostics"]
  sites = [before,after].map { |r| r.fetch("calls").map { _1.values_at("path","line","name","kind","reached") } }
  bodies = after.fetch("results").to_h { _1.values_at("name","body") }
  puts JSON.generate(file:,added:,removed:,bodies:,counts:sites.map { _1.map { |s| s[3] }.tally })
  raise unless sites.uniq.one? && added.empty? && removed.empty?
  raise unless bodies.fetch("section") == ":articles" && ["(:age | :votes)","(:votes | :age)"].include?(bodies.fetch("priority"))
  RBS::Parser.parse_signature(after["text"])
  [before["text"],after["text"]]
end
raise unless outputs.uniq.one?
