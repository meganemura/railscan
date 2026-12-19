# frozen_string_literal: true
# Run with bundle exec ruby -Itest from a generator checkout. This measures only lookup.
require "test_helper"
copy = Shop.facts.namespace("Order")
spaces = Array.new(400) { |i| copy.with(name: "Box#{i}", superclass: nil, includes: [], extends: [], prepends: [], defined_methods: []) }
facts = Shop.facts.with(namespaces: spaces)
decl = Shop.declarations
3.times do
  writer = Sigfactory::Signatures::Writer.new(facts, decl, [], [])
  GC.start
  before = GC.stat(:total_allocated_objects)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  40.times { |i| raise unless writer.sole_writer?("Box#{i}", "field=") }
  puts [Process.clock_gettime(Process::CLOCK_MONOTONIC)-start,GC.stat(:total_allocated_objects)-before,File.read("/proc/self/status")[/^VmHWM:.*/]].inspect
end
