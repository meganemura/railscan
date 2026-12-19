# frozen_string_literal: true
require_relative "chain_exit"
edges = Array.new(20_000) { |i| {key:i,target:i+1,guarded:i == 9999} }
edges += [{key:20_001,target:20_002},{key:20_002,target:20_001}]
t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
x,y = ChainExit.propagate(edges+[{key:20_000,seed:"::Order"}])
raise unless x.size == 20_001 && x[0] == "(::Order)?" && y.last[:depth] == 20_000
raise unless ChainExit.propagate(edges).first.empty?
p [Process.clock_gettime(Process::CLOCK_MONOTONIC)-t,File.read("/proc/self/status")[/^VmHWM:.*$/]]
