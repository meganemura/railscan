# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
models = flow.facts.fetch("models")
positions = data.fetch("positions")
inputs = data.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
state = {}
proof = []
MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,positions,inputs),:group_tap)
args = [root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),positions,state,proof.last]
peak = -> { File.read("/proc/self/status")[/^VmHWM:\s+(\d+)/,1]&.to_i if File.readable?("/proc/self/status") }
clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
[[],models].each do |boot|
  expected = GroupStorage.solve(*args,boot)
  initial = peak.call
  times = Array.new(15) do
    t = clock.call
    actual = GroupStorage.solve(*args,boot)
    elapsed = clock.call - t
    raise unless actual == expected
    (elapsed*1000).round(3)
  end
  p({factory:!boot.empty?,claims:expected.first.size,median_ms:times.sort[7],hwm_kib:[initial,peak.call]})
end
