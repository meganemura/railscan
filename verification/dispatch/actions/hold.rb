require "json"
require "fileutils"
require "rbs"
# Reuse the baseline for results whose precision depends on pruning an
# explicit return on the right of a truthy OR. Never widen an inferred type.
plans = JSON.parse(File.read("conditional/plans.json"))
held = plans.select { |r| !r["previous"] && r.fetch("trace").any? { |kind,_,branches| kind == "or_node" && branches == [true] } }
raise unless held.one?
file = "action_exit_probe_controller.rbs"
base = File.readlines("sig/sigfactory/#{file}")
candidate = File.readlines("conditional/#{file}")
raise unless candidate.size == base.size
held.each do |r|
  slots = base.each_index.select { |i| base[i].include?("def #{r.fetch("name")}:") }
  raise unless slots.one? && base[slots.first].end_with?("-> untyped\n")
  candidate[slots.first] = base[slots.first]
end
RBS::Parser.parse_signature(candidate.join)
File.write("held/#{file}",candidate.join)
File.write("held/reasons.json",JSON.pretty_generate(held.map { _1.merge("reason"=>"unreachable right return still checked") }))
