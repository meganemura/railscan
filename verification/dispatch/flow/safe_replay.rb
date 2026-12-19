# Check the first argument against the safe-send edge in each carry
# frame, then replay the grounded least model. The source mapping and
# closed-world premises remain outside these two checks.
require_relative "safe_cases"
lines = ["import Reach", "open Flow", "set_option maxRecDepth 4096"]
SAFE_CONTROLS.each_key do |name|
  record = JSON.parse(File.read(File.join(ARGV.fetch(0), "#{name}.json")))
  rules = record.fetch("rules").map { |h, needs| "(#{h}, #{needs.inspect})" }
  ranks = record.fetch("ranks").map { |h, rank| "(#{h}, #{rank})" }
  lines << "private def g_#{name} : List Rule := [#{rules.join(',')}]"
  lines << "private def p_#{name} : Proof := [#{ranks.join(',')}]"
  lines << "theorem valid_#{name} : check g_#{name} p_#{name} = true := by decide +kernel"
  frames = record.fetch("frames")
  frames.each_with_index do |(method, args), i|
    next unless method == "carry"
    edges = (record.fetch("active") + record.fetch("blocked")).select do |a, _, b, *|
      a == i && frames[b].first == "__receiver__"
    end
    expected = name == :ordinary || args.first != "::NilClass"
    raise unless edges.length == (expected ? 1 : 0)
    next if edges.empty?
    _, _, child, _, rule = edges.first
    raise unless frames[child].last == [args.first]
    prior = record.fetch("rules").fetch(rule).last
    raise unless prior.first == 2*i
    raise unless record.fetch("rules").fetch(rule).first == 2*child
    lines << "example : (#{prior.inspect} : List Nat).all (Flow.has p_#{name}) = true := by decide +kernel"
    lines << "example : Derive g_#{name} #{2*child} := by"
    lines << "  rw [← Flow.exact _ _ valid_#{name}]; decide +kernel"
  end
end
File.write(File.join(ARGV.fetch(0), "Safe.lean"), lines.join("\n") + "\n")
