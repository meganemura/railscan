# Splits the unproven H12 rows that are not memos by what the full reason
# says broke the union. "callee_typed": the reason names a call whose result
# is untyped, so the premise is that callee's return type. "receiver_typed":
# the reason names an untyped receiver. "exit_coverage": the reason names no
# cause, so some exit of the body (a return, a rescue, a branch) carries the
# untyped member; per-exit types are needed to say which one.
require "csv"

rows = CSV.read(ARGV[0], headers: true, col_sep: "\t", quote_char: "\u0000")
full = CSV.read(ARGV[1], headers: true, col_sep: "\t", quote_char: "\u0000")
raise "row order" unless rows.size == full.size
tally = Hash.new(0)
out = CSV.new($stdout, col_sep: "\t")
out << %w[gem owner kind name old_type premise cause]
rows.each_with_index do |r, i|
  f = full[i]
  next unless r["fix"] == "H12" && r["status"] == "unproven"
  raise "row #{i}" unless f["gem"] == r["gem"] && f["name"] == r["name"]
  text = f["reason_full"].to_s
  next if text.match?(/\(`@\w+ \|\|= /)
  premise, cause =
    if (m = text.match(/because the result of `(.*?)` on line (\d+) is untyped/)) then ["callee_typed", "#{m[1]}:#{m[2]}"]
    elsif (m = text.match(/because the receiver `(.*?)` on line (\d+) is untyped/)) then ["receiver_typed", "#{m[1]}:#{m[2]}"]
    elsif text.empty? then ["unmatched", ""]
    else ["exit_coverage", ""]
    end
  tally[premise] += 1
  out << [r["gem"], r["owner"], r["kind"], r["name"], r["old_type"], premise, cause]
end
warn tally.inspect
