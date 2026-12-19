# frozen_string_literal: true
# Paired outputs are the same observations, never additive gains.
require "json"
steep,scarp = ARGV.map { |file| File.readlines(file).grep(/^\{/).map { JSON.parse(_1) } }
a,b = [steep,scarp].map { |rows| rows.select { _1["text"] }.map { _1.fetch("text") } }
if b.size == 3
  raise "different starting signatures" unless a.first == b.first
  b = b.drop(1)
end
raise "missing arms" unless a.size == 3 && b.size == 2 && a.first == a.last
raise "signature drift" unless a.drop(1) == b
boot = (steep+scarp).map { _1.fetch("boot") }.uniq
raise "boot drift" unless boot.one?
left = steep.select { _1["source"] }.map do |r|
  [r["source"], r["coverage"], r.fetch("declarations").map { |target,types,out| raise unless types.one?; [target,types.first,out] }]
end
right = scarp.select { _1["source"] }.map { |r| [r["source"],r["coverage"],r.fetch("dispatch").map { _1.take(3) }] }
raise "different evidence" unless left.size == Integer(ENV.fetch("DIRECT_COUNT","2")) && left.sort == right.sort
raise "slot drift" unless a.all? { _1.map { |line| line.split(":").first } == a.first.map { |line| line.split(":").first } }
puts JSON.generate(boot:boot.first,direct:left.size,changed:(a[1]-a[0]).size,methods:a.first.size,restored:true)
