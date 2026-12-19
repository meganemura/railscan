# frozen_string_literal: true
require "json"
root = ARGV.fetch(0)
%w[scarp steep].each do |checker|
  load_step = ->(which) { JSON.parse(File.read("#{root}/#{checker}-#{which}/report.json")) }
  initial,final,prior,base = %w[preview/0 preview/1 exit/2 baseline/1].map { load_step.call(_1) }
  raise unless initial["evidence"].to_json.include?('"provisional":true')
  raise if final["evidence"].to_json.include?('"provisional":true')
  raise unless final["state"] == final["updated"] && prior == final
  old,now = [base,final].map { _1.fetch("positions").group_by(&:first) }
  raise unless old.keys.sort_by(&:to_s) == now.keys.sort_by(&:to_s)
  changed = []
  old.each do |loc,entries|
    typed = entries.reject { _1.last == "untyped" }
    before = typed.tally
    after = now.fetch(loc).tally
    raise loc.inspect unless before.all? { |r,n| after.fetch(r,0) >= n }
    changed << loc if entries.all? { _1.last == "untyped" } && now.fetch(loc).all? { _1.last != "untyped" }
  end
  p [checker,changed.size]
end
