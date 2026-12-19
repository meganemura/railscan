require "json"
raise unless ARGV.size == 2
outputs = ARGV.map do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  proof = rows.find { _1.key?("ingress") }.fetch("ingress")
  raise unless proof["type"] == "bool?" && proof["proof"].map { _1["nullable"] }.sort_by(&:to_s) == [false,true]
  stages = rows.select { _1["text"] }
  before,fresh,joined,restored = stages
  raise unless before == restored && stages.all? { _1["failed"].empty? && _1["diagnostics"] == before["diagnostics"] }
  raise unless stages.map { _1["calls"].map { |c| c.values_at("path","line","name","kind","reached") } }.uniq.one?
  raise unless fresh["text"].include?("(untyped flag)") && joined["text"].include?("(bool? flag)")
  names = proof["proof"].map { _1["caller"] }
  raise unless names.sort == %w[blank latest]
  raise unless joined["results"].select { names.include?(_1["name"]) }.map { _1["body"] } == ["(:age | :votes)"]*2
  p [path,before["calls"].map { _1["kind"] }.tally,before["diagnostics"]]
  stages.map { _1["text"] }
end
raise unless outputs.uniq.one?
