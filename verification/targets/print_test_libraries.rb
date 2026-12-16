# Prints the test libraries the facts of a target copy hold.
require "json"
facts = JSON.parse(File.read(ARGV.fetch(0)))
p facts["sigfactory"]
puts JSON.pretty_generate(facts["test_libraries"].map { |l| l.merge("outside" => l["outside"].map { _1.dig("namespace", "name") }, "named" => l["named"].map { _1.dig("namespace", "name") }) })
p facts["referenced"]&.select { _1["path"].include?("Capybara") }
p (facts["outside"] || []).map { _1.dig("namespace", "name") }.grep(/Capybara/)
p (facts["untyped_constants"] || []).first(20)
facts["test_libraries"].each { puts [_1["feature"], _1["debug"]].inspect }
puts File.read("/tmp/sigfactory-debug.txt") if File.exist?("/tmp/sigfactory-debug.txt")
