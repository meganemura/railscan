# frozen_string_literal: true

# Replay 1524 comment 3155b7f0. Never turn these observations into facts.
require_relative "wire"
data = Wire.read(File.join(__dir__, "shop.json"))
inputs, before, after = data.fetch_values("independent", "before", "after")
raise "unexpected controls" unless inputs.size == 4 && inputs.all? { _1["reach"] == "unknown" }
puts "import Gaps", "open Permit.Inventory"
{ baseline: inputs, original: before.fetch("listed"), removed: after.fetch("listed") }.each do |name, xs|
  puts "def #{name} : List Origin := [#{xs.map { Wire.origin(_1) }.join(', ')}]"
end
puts 'example : gaps baseline original = [] := by decide +kernel',
     'example : (gaps baseline removed).map (fun o => o.path.site) = ["OtherWriterController"] := by decide +kernel'
[before, after].each do |proposal|
  raise "unexpected evidence" unless proposal.fetch("rows").empty?
  puts "example : #{Wire.term(inputs, proposal, Wire::RBS_TEXT)} = false := by decide +kernel"
end

# Counterfactuals use copies, never the stored unknown records.
live = inputs.to_h { |o| [o.fetch("site"), o.merge("reach" => "live")] }
ordinary = live.fetch_values("PathConsumerController", "PermitPathController")
writer = live.fetch("OtherWriterController")
reader = live.fetch("OtherReaderController")
propose = lambda do |os|
  { "listed" => os, "rows" => os.map { |o| { "origin" => o, "proved" => PermitCheck::NEEDS } } }
end
proposal = propose.call(ordinary)
puts "theorem conditionalOK : #{Wire.term(ordinary, proposal, Wire::RBS_TEXT)} = true := by decide +kernel",
     "#check fun {V : Type} (w : Permit.World V) => derive (w := w) conditionalOK"
[[writer, "setter"], [reader, "helper"]].each do |child, need|
  required = ordinary + [child]
  puts "example : #{Wire.term(required, proposal, Wire::RBS_TEXT)} = false := by decide +kernel"
  changed = propose.call(required)
  changed["rows"].last["proved"] = PermitCheck::NEEDS - [need]
  puts "example : #{Wire.term(required, changed, Wire::RBS_TEXT)} = false := by decide +kernel"
end
