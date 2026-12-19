# Counts the unproven H12 rows that are not memos by the shape of the
# expression the body ends with, as the withheld reason quotes it. A short
# reason has no expression and counts as truncated.
require "csv"; require "prism"
t = Hash.new(0); ex = {}
CSV.foreach(ARGV[0], headers: true, col_sep: "\t", quote_char: "\u0000") do |r|
  next unless r["fix"] == "H12" && r["status"] == "unproven" && !r["reason"].include?("||=")
  x = r["reason"][/\(`(.*?)`\)/, 1]
  k = if x.nil? then "truncated"
  else
    n = Prism.parse(x).value.statements&.body&.last
    case n
    when nil then "empty"
    when Prism::CallNode then n.receiver.nil? ? "call:self" : (n.receiver.is_a?(Prism::InstanceVariableReadNode) ? "call:on_ivar" : "call:recv")
    else n.class.name.split("::").last.sub(/Node\z/, "")
    end
  end
  k += "/old:#{r["old_type"].include?("|") ? "union" : "single"}"
  t[k] += 1; ex[k] ||= [r["gem"], r["owner"], r["name"], r["old_type"], x.to_s[0, 80]]
end
t.sort_by { -_2 }.each { |k, v| puts [v, k, ex[k].inspect].join("\t") }
