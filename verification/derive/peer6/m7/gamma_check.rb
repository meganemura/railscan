# frozen_string_literal: true

# Checks a layered ledger against Hypotheses.lean.
#
# Input: a TSV with a header holding row_id, layer, assumes, deps, and
# optionally withdrawn (0/1). assumes and deps are comma-separated.
# Usage: ruby gamma_check.rb LEDGER.tsv [REFUTED_ID ...]
#
# It checks what the model's `lower` field and `withdrawExact` need: every
# dep names a row on a strictly lower layer, Gamma is the closure of
# assumes over deps, and a row is withdrawn exactly when its Gamma holds a
# refuted id. Withdrawals the ledger states are compared with that rule.

require "set"

path, *refuted = ARGV
abort "usage: ruby gamma_check.rb LEDGER.tsv [REFUTED_ID ...]" unless path
refuted = refuted.to_set

lines = File.readlines(path, chomp: true)
head = lines.shift.split("\t")
col = ->(name) { head.index(name) }
%w[row_id layer assumes deps].each { |c| abort "missing column #{c}" unless col.(c) }
split = ->(s) { s.to_s.split(",").map(&:strip).reject(&:empty?) }

rows = {}
lines.each_with_index do |line, n|
  f = line.split("\t", -1)
  id = f[col.("row_id")]
  abort "duplicate row #{id} at line #{n + 2}" if rows.key?(id)
  rows[id] = {
    layer: Integer(f[col.("layer")]),
    assumes: split.(f[col.("assumes")]),
    deps: split.(f[col.("deps")]),
    withdrawn: col.("withdrawn") ? f[col.("withdrawn")] == "1" : nil
  }
end

problems = Hash.new(0)
examples = Hash.new { |h, k| h[k] = [] }
note = lambda do |kind, text|
  problems[kind] += 1
  examples[kind] << text if examples[kind].size < 5
end

rows.each do |id, r|
  r[:deps].each do |d|
    dep = rows[d]
    if dep.nil?
      note.(:missing_dep, "#{id} -> #{d}")
    elsif dep[:layer] >= r[:layer]
      note.(:not_lower, "#{id} (#{r[:layer]}) -> #{d} (#{dep[:layer]})")
    end
  end
end

# Gamma by increasing layer, so every dep is done first; a dep that is not
# lower was reported and is still followed, once.
gamma = {}
rows.sort_by { |_, r| r[:layer] }.each do |id, _|
  stack = [id]
  seen = Set[id]
  g = Set.new
  until stack.empty?
    cur = rows[stack.pop]
    next unless cur
    g.merge(cur[:assumes])
    cur[:deps].each { |d| stack << d if seen.add?(d) }
  end
  gamma[id] = g
end

withdrawn = rows.keys.select { |id| gamma[id].intersect?(refuted) }.to_set
rows.each do |id, r|
  next if r[:withdrawn].nil?
  if r[:withdrawn] && !withdrawn.include?(id)
    note.(:over_withdrawn, id)
  elsif !r[:withdrawn] && withdrawn.include?(id)
    note.(:kept_but_should_go, "#{id} holds #{(gamma[id] & refuted).first}")
  end
end

puts "rows\t#{rows.size}"
puts "layers\t#{rows.values.map { _1[:layer] }.uniq.size}"
puts "hypotheses\t#{rows.values.flat_map { _1[:assumes] }.uniq.size}"
puts "refuted\t#{refuted.size}"
puts "withdrawn_by_rule\t#{withdrawn.size}"
%i[missing_dep not_lower over_withdrawn kept_but_should_go].each do |k|
  puts "#{k}\t#{problems[k]}"
  examples[k].each { |e| puts "  #{e}" }
end
exit(problems.values.sum.zero? ? 0 : 1)
