require_relative "project_slots"

derived, saved, ledger, exits = ARGV
report = ProjectSlots.run(derived,saved,ledger)
extra = JSON.parse(File.read(exits))
raise unless extra["verified"] == false && extra["boot"] == report[:hashes][1]
facts,results = %w[facts results].map { JSON.parse(File.read("#{saved}/full/#{_1}.json")) }
table = Derived.slots(facts,results)
report[:rows].each do |row|
  next unless row[:status] == "gain"
  dest = table.fetch(row[:key])
  if row[:slot].zero?
    dest["result"] = true
  else
    dest["params"][row[:parameter]] = true
  end
end
raise unless Derived.summary(table) == report[:projected]
extra.fetch("edits").each do |row|
  raise unless facts.dig("inputs","files",row.fetch("path")) == row.fetch("sha")
  key = row.fetch("key")
  raise if report[:rows].any? { _1[:key] == key }
  dest = table.fetch(key)
  raise if dest.fetch("result")
  raise unless ["bool","bool?"].include?(row.fetch("type"))
  dest["result"] = true
end
puts JSON.generate({verified:false,base:report[:base],controllers:report[:projected],combined:Derived.summary(table)})
