require "json"
require "rbs"
raise unless ARGV.size == 2
outputs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  initial,base,evidence,first,final = rows
  raise unless rows.size == 5 && evidence.dig("evidence","stored","type") == "(::String | nil)"
  raise unless initial["raw"].scan(/  def (?:display|label|label=): .* -> untyped$/).size == 3
  raise unless final["candidate"].include?("@label: (::String | nil)")
  RBS::Parser.parse_signature(final["candidate"])
  stages = [base,first,final].map do |row|
    raise unless row["failed"].empty? && row["diagnostics"].empty?
    bodies = row["results"].to_h { [_1["name"],_1["body"]] }
    raise unless bodies.fetch("submit") == "::String"
    row["calls"].to_h { |c| [c.values_at("path","line","name"),c.values_at("kind","reached")] }
  end
  before,after = stages.first,stages.last
  raise unless before.keys.sort == after.keys.sort && before.size == base["calls"].size
  changes = before.select { |key,v| v != after[key] }
  p [file,before.size,changes,after.slice(*changes.keys)]
  raise unless changes.keys.map(&:last) == ["upcase"]
  raise unless after.fetch(changes.keys.first) == ["typed",["::String#upcase"]]
  raise unless final["candidate"].include?("def display: () ?{ (?) -> untyped } -> (::String | nil)")
  [initial["raw"],final["candidate"],before,after]
end
raise unless outputs.uniq.one?
