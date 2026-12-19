# frozen_string_literal: true

# Rebuild the Horn program from the ordered edge inventory, not the
# submitted Horn rules. Use only the pinned synthetic fixture producer.
require "digest"

root = File.expand_path(ARGV.fetch(0))
{ "flow.rb" => "8d911bdbae3e225922e3190659dcdd4458c5506ad7385c60dd937f187116b2af",
  "cases.rb" => "f57ad54c114841d516440a3da877c61729d79bdec81943470a7bcec425a89d83" }.each do |f, expected|
  raise "unexpected reader" unless Digest::SHA256.file(File.join(root, f)).hexdigest == expected
end
require File.join(root, "cases")

def pairs(xs)
  "[" + xs.map { |a, b| "(#{a}, #{b.inspect})" }.join(", ") + "]"
end

puts "import Sequence", "open Sequence"
Cases::CASES.each do |name, source|
  data = Flow::Program.new(source).analyze
  frames = data.fetch(:frames)
  roots = frames.each_index.select { |i| frames[i].first == :start }
  edges = (data.fetch(:active) + data.fetch(:blocked)).sort_by(&:last)
  raise "duplicate edge" unless edges.map(&:last).uniq.size == edges.size
  prog = frames.each_index.map { |i| [i, []] }
  tests = []
  edges.each do |i, pos, child, _, rule|
    raise "target" unless data.fetch(:sites).fetch(pos).first == frames.fetch(child).first
    prior = prog.fetch(i).last
    raise "edge order" unless data.fetch(:rules).fetch(rule) == [2 * child, [2 * i] + prior.map { 2 * _1 + 1 }]
    active = data.fetch(:active).any? { _1.last == rule }
    tests << "example : fires p_#{name} #{i} #{prior.inspect} = #{active} := by decide +kernel"
    prior << child
  end
  puts "def r_#{name} := compile #{roots.inspect} #{pairs(prog)}",
       "def p_#{name} : Flow.Proof := #{pairs(data.fetch(:ranks))}",
       "example : r_#{name} = #{pairs(data.fetch(:rules))} := by decide +kernel",
       "theorem ok_#{name} : Flow.check r_#{name} p_#{name} = true := by decide +kernel",
       "example : Flow.check r_#{name} p_#{name}.tail = false := by decide +kernel",
       *tests
  warn "#{name}: #{roots.size} entries, #{data[:active].size} active, #{data[:blocked].size} blocked"
end
