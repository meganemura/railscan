# frozen_string_literal: true
# Cross-check common producers, enqueue domains, application signatures
# and source identities. Compare call spans within each checker only.
require "json"
root,control,variant,out = ARGV
raise if File.exist?(out)
def final(dir)
  path = Dir["#{dir}/*/report.json"].max_by { File.basename(File.dirname(_1)).to_i }
  data = JSON.parse(File.read(path))
  raise "unstable" unless data["state"] == data["updated"]
  data
end
results = %w[scarp steep].map do |checker|
  a,b = [control,variant].map { final("#{root}/#{checker}-#{_1}") }
  raise unless a.values_at("sources","facts_sha") == b.values_at("sources","facts_sha")
  raise unless a["positions"].map(&:first).tally == b["positions"].map(&:first).tally
  key = ->(r) { r["positions"].map { |loc,kind,decl,_| [loc,kind,decl] }.tally }
  calls = key.call(b)
  lost = key.call(a).select { |k,n| k[1] == "typed" && calls.fetch(k,0) < n }
  old = a["state"].to_h
  current = b["state"].to_h
  delta = current.reject { |k,v| v == old[k] }.to_a
  {checker:,sources:b["sources"],facts:b["facts_sha"],baseline:a["summary"],after:b["summary"],
   delta:,invalidated:old.reject { |k,v| v == current[k] }.to_a,lost:lost.to_a,
   added:b["notes"].tally.reject { |k,n| n <= a["notes"].count(k) },
   removed:a["notes"].tally.reject { |k,n| n <= b["notes"].count(k) },
   gates:b["evidence"].select { _1.key?("chain") }.map { _1.slice("owner","chain","site","path","rule","tasks","entry","domains","open") }}
end
x,y = results
raise unless x.values_at(:facts,:sources) == y.values_at(:facts,:sources)
shared = x[:delta] & y[:delta]
report = {verified:false,results:,shared:,only_scarp:x[:delta]-shared,only_steep:y[:delta]-shared}
File.open(out,"wx") { _1.write(JSON.pretty_generate(report)) }
p [shared.map { _1.first[1] }.tally,results.map { _1.values_at(:invalidated,:lost,:added,:removed).map(&:size) }]
