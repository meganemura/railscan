# For the H12 rows whose reason names an untyped callee, looks the callee up
# among the withheld rows of the same gem by method name. A callee that is
# itself withheld can carry its caller back once it is re-typed; the caller
# then inherits the callee's premise. A callee that is not withheld was
# untyped before the soundness fixes too, so the caller needs a new rule.
# Matching by name alone over-counts where several owners share a name.
require "csv"
require "json"

premises = CSV.read(ARGV[0], headers: true, col_sep: "\t", quote_char: "\u0000")
sorted = File.readlines(ARGV[1]).map { JSON.parse(_1) }
by_name = sorted.group_by { [_1["gem"], _1["name"]] }
tally = Hash.new(0)
premises.each do |r|
  next unless r["premise"] == "callee_typed"
  callee = r["cause"].to_s.sub(/:\d+\z/, "")[/([A-Za-z_][A-Za-z0-9_]*[?!=]?)\z/, 1]
  hits = by_name[[r["gem"], callee]] || []
  key = if hits.empty? then "callee_not_withheld"
        else "callee_withheld:" + hits.map { _1["state"] == "contradicted" ? "contradicted" : _1["why"] }.uniq.sort.join("+")
        end
  tally[key] += 1
end
tally.sort_by { -_2 }.each { |k, v| puts "#{v}\t#{k}" }
