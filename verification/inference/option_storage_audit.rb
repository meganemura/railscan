require "json"
ARGV.each do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }.select { _1["stage"] }
  raise unless rows.map { _1["stage"] } == %w[base domain literal storage reopened]
  baseline = rows.first["diagnostics"]
  check = rows[3]
  puts JSON.generate(file:,added:check["diagnostics"]-baseline,removed:baseline-check["diagnostics"],
    failed:check["failed"],restored:rows.last.values_at("candidate","diagnostics","calls") == rows[2].values_at("candidate","diagnostics","calls"),
    body:check["results"].map { _1.values_at("name","body") })
end
