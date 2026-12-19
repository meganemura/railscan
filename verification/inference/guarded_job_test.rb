# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root)
data = JSON.parse(File.read(report))
proof = data["evidence"].find { _1["owner"] == "::BatchJob" }
calls = proof.fetch("producers").map { |r| Struct.new(*r.keys.map(&:to_sym)).new(*r.values) }
raise unless calls.size == 2
run = ->(positions) { RestJob.solve(flow,calls,[],positions,forward:false).first }
positions = data["positions"]
expected = {["::BatchJob",:rest,:perform]=>"::Order"}
raise unless run.call(positions) == expected
%w[lookup orders build].each { |name| raise unless run.call(positions.reject { _1.first.last == name }).empty? }
row = flow.rows.find { _1[:key] == ["::EnqueueBatch",:instance,:update] }
source = File.read(File.join(root,row[:path]))
original = row[:node]
[["return false","false"],["&& @record.persisted?", "|| @record.persisted?"],
 ["ready? && @record.save\n      BatchJob.perform_later(@record)\n    end\n  end\nend",
  "ready? || @record.save\n      BatchJob.perform_later(@record)\n    end\n  end\nend"],
 ["return false","return false; @record = nil"]].each do |a,b|
  modified = source.sub(a,b)
  raise if modified == source
  parsed = Prism.parse(modified)
  raise unless parsed.success?
  row[:node] = parsed.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :update }
  raise b unless run.call(positions).empty?
end
row[:node] = original
raise unless run.call(positions) == expected
["(::Order | ::Money | nil)", "(::Order & ::Money)", "nil","untyped"].each do |type|
  calls.last.arguments[0][1] = type
  raise type unless run.call(positions).empty?
end
