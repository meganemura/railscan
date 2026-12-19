require "json"
raise unless ARGV.size == 2
outputs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  stages = rows.select { _1["stage"] }
  expected_stages = %w[base domain literal]
  expected_stages += %w[storage reopened] if ENV["STORAGE"]
  raise unless stages.map { _1["stage"] } == expected_stages
  expected = [4,5].map { |line| [line,"Type `(::String | nil)` does not have method `to_sym`"] }
  raise unless stages.all? { _1["diagnostics"] == expected && _1["failed"].empty? }
  calls = stages.map { _1["calls"].map { |c| c.values_at("path","line","name","kind","reached") } }
  raise unless calls.uniq.one?
  base,domain,literal = stages.map { _1.fetch("candidate") }
  if ENV["STORAGE"]
    stored = stages[3].fetch("candidate")
    raise unless stages.last["candidate"] == literal
    raise unless stages.last.values_at("calls","diagnostics") == stages[2].values_at("calls","diagnostics")
    raise unless stored.include?("@bucket: (:articles | :notes | nil)") && stored.include?("@ordering: (:age | :votes | nil)")
    if ENV["GENERIC"]
      bodies = stages[3].fetch("results").to_h { [_1["name"],_1["body"]] }
      raise unless bodies.values_at("section","priority") == %w[:articles :age]
      raise unless stored.scan(/def (bucket|ordering): .* -> Choice[01]$/).size == 2
      raise unless stored.include?("::Filters[:articles, (:age | :votes)]") && stored.include?("::Filters[(:articles | :notes), :age]")
    else
      raise unless stored.scan(/def (bucket|ordering): .* -> \(:.* \| nil\)$/).size == 2
    end
  end
  keep = ->(text) { text.lines.reject { _1.match?(/def self\.(section|priority):/) } }
  raise unless [base,domain,literal].map(&keep).uniq.one?
  raise unless base.scan(/def self\.(section|priority): .* -> untyped$/).size == 2
  raise unless domain.include?("(:articles | :notes)") && domain.include?("(:age | :votes)")
  raise unless rows.first.dig("facts","values") == %w[articles age]
  raise unless literal.include?("(:articles)") && literal.include?("(:age)")
  p [file,calls.first.map { _1[3] }.tally]
  stages.map { _1["candidate"] }
end
raise unless outputs.uniq.one?
