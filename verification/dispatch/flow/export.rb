# Recompute the selected fragment from source. Export a conditional model
# and independently check the least-model certificate with Lean's kernel.
require_relative "cases"
require "fileutils"
out = File.expand_path(ARGV.fetch(0))
FileUtils.mkdir_p(out)
def lean(xs)
  "[" + xs.map { |a,b| "(#{a}, #{b.inspect})" }.join(", ") + "]"
end
lines = ["import Reach", "open Flow"]
Cases::CASES.each do |label, source|
  record = Flow::Program.new(source).analyze
  File.write(File.join(out, "#{label}.json"), JSON.pretty_generate(record.merge(source:)))
  p = record.fetch(:ranks)
  rules = lean(record.fetch(:rules))
  lines << "private def r_#{label} : List Rule := #{rules}"
  lines << "private def p_#{label} : Proof := #{lean(p)}"
  lines << "theorem checked_#{label} : check r_#{label} p_#{label} = true := by decide +kernel"
  lines << "theorem exact_#{label} : ∀ x, has p_#{label} x = true ↔ Derive r_#{label} x := Flow.exact r_#{label} p_#{label} checked_#{label}"
  lines << "example : check r_#{label} #{lean(p.drop(1))} = false := by decide +kernel"
  lines << "example : check r_#{label} #{lean(p.to_a + [[2 * record[:frames].size, 0]])} = false := by decide +kernel"
  # An ungrounded completion on a cycle must fail even if added to the claim.
  record[:frames].each_index do |i|
    next if p.key?(2*i+1)
    lines << "example : ¬ Derive r_#{label} #{2*i+1} := by"
    lines << "  rw [← exact_#{label}]; decide +kernel"
  end
end
lines << "#print axioms exact_narrow"
File.write(File.join(out, "Replay.lean"), lines.join("\n") + "\n")
system("lean", "-o", File.join(out, "Reach.olean"), "verification/dispatch/flow/Reach.lean", exception: true)
system({"LEAN_PATH" => out}, "lean", File.join(out, "Replay.lean"), exception: true)
