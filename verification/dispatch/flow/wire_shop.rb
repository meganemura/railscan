# Convert the fixed test inventory into 1524's independent and proposal
# streams. Positions identify requested definitions even on a displaced root.
require "fileutils"
require File.expand_path(ARGV.fetch(0))
require File.join(File.expand_path(ARGV.fetch(1)), "permit_paths")
require File.join(File.expand_path(ARGV.fetch(1)), "permit_archive")
source = PermitPaths::SOURCE
report = JSON.parse(File.read(ARGV.fetch(2)))
out = ARGV.fetch(3)
FileUtils.mkdir_p(out)
sha = Digest::SHA256.hexdigest(source)
raise unless sha == report.fetch("base_sha")
caller_row = PermitContext.rows(source).fetch(0)
reader = PermitPlan.candidates(source).fetch(0)
raise unless report.fetch("ranges") == caller_row.values_at(:write_range, :read_range)

# This fixture is ASCII. Character columns are byte columns only here.
raise unless source.ascii_only?
span = lambda do |a, x, b, y|
  [source.lines.take(a-1).join.bytesize + x, source.lines.take(b-1).join.bytesize + y]
end
origin = lambda do |root|
  name = root.delete_prefix("::")
  {"site" => name, "write" => "literal", "caller_sha" => sha, "helper_sha" => sha,
   "install" => span.call(*caller_row[:write_range]), "clean" => span.call(*caller_row[:read_range]),
   "permit" => span.call(*reader[:send_range]), "context" => "shop.load.#{name}", "reach" => "unknown"}
end
inputs = report.fetch("required").map(&origin)
save = ->(name, obj) { File.write(File.join(out, "#{name}.json"), JSON.pretty_generate(obj)) }
save.call("independent", inputs)
tests = ["import Inventory", "open Permit.Inventory"]
%w[before after truncated].each do |phase|
  listed = report.fetch(phase).map(&origin)
  data = {"listed" => listed, "rows" => []}
  save.call(phase, data)
  tests << "example : #{Wire.term(inputs, data, Wire::RBS_TEXT)} = false := by decide +kernel"
end
# Separate hypothetical controls. Never serialize them as measured evidence.
parent, child = %w[PermitPathController OtherWriterController].map do |name|
  inputs.find { _1["site"] == name }.merge("reach" => "live")
end
proposal = {"listed" => [parent], "rows" => [{"origin" => parent, "proved" => PermitCheck::NEEDS}]}
tests << "example : #{Wire.term([parent], proposal, Wire::RBS_TEXT)} = true := by decide +kernel"
tests << "example : #{Wire.term([parent, child], proposal, Wire::RBS_TEXT)} = false := by decide +kernel"
File.write(File.join(out, "Shop.lean"), tests.join("\n") + "\n")
