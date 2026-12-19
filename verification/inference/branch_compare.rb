# frozen_string_literal: true
require "json"

def canonical(row)
  return [row.fetch("method_source"),"explicit",canonical(row.except("exit"))] if row["exit"]
  if row.key?("arms")
    return [row.fetch("source"),row.fetch("result"),row.fetch("arms").map { canonical(_1) }]
  end
  return row if row["exception"]
  return row.fetch("result") unless row["coverage"]
  steps = if row.key?("dispatch")
    row.fetch("dispatch").map { _1.take(3) }
  else
    row.fetch("declarations").map { |name,list,type| raise unless list.one?; [name,list.first,type] }
  end
  [row.fetch("source"),row.fetch("coverage"),steps,row["keywords"]]
end

raise "two checker logs" unless ARGV.size == 2
pairs = ARGV.map do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  boot = rows.map { _1.fetch("boot") }.uniq
  raise "boot" unless boot.one?
  arms = rows.select { _1.key?("text") }
  raise "withdrawal" unless arms.map { _1.fetch("enabled") } == [false,true,false] && arms.first == arms.last
  proof = rows.reject { _1.key?("text") }.map { canonical(_1) }.sort_by { |r| [r.first,r[1].to_s] }
  [arms,proof]
end
raise "different signatures or evidence" unless pairs.uniq.one?
arms,proof = pairs.first
delta = arms[1]["text"] - arms.first["text"]
names = delta.map { _1.match(/def (\w+):/)[1] }.sort
candidates = ARGV.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }.filter_map { _1["name"] }.sort }.max_by(&:size)
explicit = proof.select { _1[1] == "explicit" }
if names.include?("refused")
  raise "missing return" unless explicit.one? && explicit.first.last[1] == "::String"
  raise "missing tail" unless proof.any? { |p| p.first == explicit.first.first && p[1] != "explicit" && p[2].last.last == "::Integer" }
  raise "lost return" unless %w[refused again].all? { |name| delta.any? { _1.include?("def #{name}:") && _1.end_with?(" -> (::Integer | ::String)\n") } }
  names.delete("again")
else
  raise "unexplained explicit exit" unless explicit.empty?
end
if names.include?("forwarded")
  raise "no producer" unless candidates.include?("routed") && names.include?("routed")
  expected = delta.find { _1.include?("def routed:") }.sub("def routed:", "def forwarded:")
  raise "forwarded type" unless delta.include?(expected)
  names.delete("forwarded")
end
raise "unverified change" unless candidates.size + explicit.size == proof.size && (names - candidates).empty? && (candidates - names - %w[rejected unresolved refused]).empty?
raise "unknown exit" unless (names & %w[unsafe_choice total rejected uncertain unresolved]).empty?
puts JSON.generate(boot:arms.first["boot"],definitions:arms.first["text"].size,derived:delta.size,delta:)
