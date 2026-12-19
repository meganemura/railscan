# frozen_string_literal: true

# Withdraw the body containing the most widely shared speculative edge
# and restore it. The underlying ledger stays untouched. Neither run
# grants closure to the lexical guesses in the audit.
require_relative "dispatch_audit"
require_relative "incremental_graph"
def measure_retraction_time
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  yield
  Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
end

if $PROGRAM_NAME == __FILE__
  audit = Inference::DispatchAudit.scan(*ARGV)
  report = audit.report
  key = report.fetch(:roots).fetch(0).first
  rows = audit.equations
  id = rows.keys.find { _1.first == key } or abort "no such body"
  body = rows.fetch(id)
  before = Inference::ResultGraph.new(rows).solve
  store = nil
  build = measure_retraction_time { store = Inference::IncrementalGraph.new(rows) }
  raise "initial mismatch" unless store.snapshot == before

  snapshots = Inference::IncrementalGraph.new(rows)
  runs = [nil, body].cycle(3).map do |replacement|
    replacement ? rows[id] = replacement : rows.delete(id)
    touched = oracle = nil
    incremental = measure_retraction_time { touched = store.replace(id => replacement) }
    scan = measure_retraction_time { snapshots.reconcile(rows) }
    rebuild = measure_retraction_time { oracle = Inference::ResultGraph.new(rows).solve }
    raise "stale value or gap" unless store.snapshot == oracle && snapshots.snapshot == oracle
    { present: !!replacement, revisited: touched.size, incremental:, scan:, rebuild: }
  end
  raise "restoration failed" unless store.snapshot == before
  puts JSON.pretty_generate(body: key, slots: rows.size, build:, runs:)
end
