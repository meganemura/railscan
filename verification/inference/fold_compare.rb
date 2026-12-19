# frozen_string_literal: true
require "json"
before,after = ARGV.map { JSON.parse(File.read(_1)) }
raise unless before["paths"] == after["paths"]
a,b = [before,after].map { _1.fetch("calls") }
raise unless a.map(&:first).tally == b.map(&:first).tally
known = a.select { _1[1] == "typed" }.map(&:first)
typed = b.select { _1[1] == "typed" }
added = typed.reject { known.include?(_1.first) }
uncertain = added.select do |site,_,targets,type|
  site.last == "[]" && targets == ["::Hash#[]"] && !type.end_with?("?")
end
logic = added.select { _1.last.start_with?("<%") }
puts JSON.generate(total:a.size,prior:known.size,current:typed.size,added:,uncertain:,logic:,
  candidate:added-uncertain-logic,lost:known-typed.map(&:first),
  same_diagnostics:before["notes"].tally == after["notes"].tally,verified:false)
