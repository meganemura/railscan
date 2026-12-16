# Prints the test libraries the facts of a target copy hold.
require "json"
facts = JSON.parse(File.read(ARGV.fetch(0)))
p facts["sigfactory"]
puts JSON.pretty_generate(facts["test_libraries"]).lines.first(120).join
