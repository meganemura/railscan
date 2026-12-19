# frozen_string_literal: true
require "json"
reports = ARGV.map { JSON.parse(File.read(_1)) }
raise unless reports.size == 2 && reports.map { _1.first.fetch("reader") }.uniq.size == 2
added = reports.map do |base,negative,proposal|
  raise unless base.fetch("entries").tally == proposal.fetch("entries").tally &&
    negative.fetch("entries").tally == base.fetch("entries").tally
  inspect_site = negative.fetch("lost").fetch(0)
  raise unless negative["lost"].one? && inspect_site.last == "inspect"
  raise unless proposal.fetch("lost").empty?
  [base,proposal].each do |report|
    call = report.fetch("calls").select { _1.first == inspect_site }
    raise unless call.one? && call.first[1] == "typed" && call.first[2] == ["::Kernel#inspect"]
  end
  raise unless proposal.fetch("added").tally == negative.fetch("added").tally
  puts [base["reader"],base["calls"].size,*[base,negative,proposal].map { |r| r["calls"].count { _1[1] == "typed" } }].inspect
  proposal["added"].tally
end
raise unless added.first == added.last
