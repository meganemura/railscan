# frozen_string_literal: true

# Compare complete sweeps and component collapse on the same seeded ring.
# The sweep is a reference for closed unions only, not an external-input rule.
require_relative "result_graph"

if $PROGRAM_NAME == __FILE__
  mode, size = ARGV
  n = Integer(size)
  abort "expected a positive size" unless n.positive?
  rows = n.times.to_h do |i|
    [i, Inference::Equation.new(i.zero? ? ["String"] : [], [(i + 1) % n], [])]
  end
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  case mode
  when "sweep"
    values = rows.transform_values { _1.values.to_set }
    loop do
      changed = false
      rows.each do |slot, row|
        old = values[slot].size
        row.dependencies.each { values[slot].merge(values.fetch(_1)) }
        changed = true if values[slot].size != old
      end
      break unless changed
    end
  when "scc"
    answers = Inference::ResultGraph.new(rows).solve
    raise unless answers.values.all?(&:settled?)
    values = answers.transform_values(&:values)
  else abort "expected sweep or scc"
  end
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  raise unless values.size == n && values.values.all? { _1 == Set["String"] }

  puts [mode, n, elapsed.round(6)].join(" ")
end
