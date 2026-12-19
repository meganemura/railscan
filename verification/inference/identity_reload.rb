# frozen_string_literal: true
require "json"
# The edited run must agree with a fresh run at every step, including
# signatures still missing from a previously converged iteration.
def records(path)
  File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
end
raise "closed open edited" unless ARGV.size == 3
closed,external,edited = ARGV.map { |file| records(file) }
arms = ->(rows) { rows.select { _1.key?("text") } }
a,b,c = [closed,external,edited].map(&arms)
raise "missing arms" unless [a,b].all? { _1.map { |r| r.fetch("enabled") } == [false,true,false] }
raise "stale result" unless c == [a.first,a[1],b[1],a[1],a.last]
evidence = ->(rows) { rows.select { _1.key?("target") }.uniq }
expected = evidence.call(closed+external)
raise "incomplete proof" unless expected.map { _1.fetch("boot") }.uniq.size == 2
raise "stale evidence" unless expected == evidence.call(edited)
puts "Restored five arms, #{expected.size} distinct witnesses."
