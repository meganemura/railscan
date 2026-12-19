# frozen_string_literal: true
require "json"
root = ARGV.fetch(0)
def key(r)
  r.fetch("positions").group_by(&:first)
end
def check(a,b)
  raise unless a.values_at("facts_sha","sources") == b.values_at("facts_sha","sources")
  left,right = [a,b].map { key(_1) }
  raise "population drift" unless left.transform_values(&:size) == right.transform_values(&:size)
  gained,lost,changed = [],[],[]
  left.each do |pos,hits|
    get = ->(calls) { calls.select { _1[1] == "typed" }.map { _1[2] }.tally }
    old,now = [hits,right.fetch(pos)].map(&get)
    missing = old.any? { |t,n| n > now.fetch(t,0) }
    if missing
      (now.values.sum < old.values.sum ? lost : changed) << pos
    elsif now.values.sum > old.values.sum
      gained << pos
    end
  end
  {gained:,lost:,changed:,added_notes:b["notes"].tally.select { |k,n| n > a["notes"].count(k) },
   removed_notes:a["notes"].tally.select { |k,n| n > b["notes"].count(k) }}
end
states = {}
comparisons = {}
ARGV.drop(1).each do |checker|
  runs = %w[args state open].to_h do |mode|
    files = Dir["#{root}/#{checker}-#{mode}/*/report.json"].sort_by { File.basename(File.dirname(_1)).to_i }
    rounds = files.map { JSON.parse(File.read(_1)) }
    raise unless rounds.first["state"].empty? && rounds.last["state"] == rounds.last["updated"]
    rounds.each_cons(2) { |a,b| raise unless a["updated"] == b["state"] }
    p [checker,mode,rounds.size,rounds.last["summary"],rounds.last["positions"].count { _1[1] == "typed" }]
    [mode,rounds]
  end
  states[checker] = runs.transform_values { _1.last["state"].to_h }
  comparisons[checker] = {}
  [[:control,runs["args"].last],[:original,runs["state"].first],[:open,runs["open"].last]].each do |label,base|
    delta = check(base,runs["state"].last)
    comparisons[checker][label] = delta
    p [label,delta.transform_values(&:size)]
  end
end
raise if states.empty?
consensus = states.values.map { _1["state"] }.reduce { |a,b| a.select { |k,v| b[k] == v } }
File.write("#{root}/comparison.json",JSON.pretty_generate({comparisons:,consensus:consensus.to_a,verified:false}))
