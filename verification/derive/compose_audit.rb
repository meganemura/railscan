# frozen_string_literal: true
require "json"
base,dir = ARGV
def read(f)
  JSON.parse(File.read(f))
end
def index(r)
  calls = r.fetch("calls")
  counts = calls.map { _1.first.values_at(0,1,3) }.tally
  out = calls.to_h do |k,t,_|
    short = k.values_at(0,1,3)
    [counts[short] == 1 ? short : k,t]
  end
  raise unless out.size == 314
  out
end
all = %w[scarp steep].map do |reader|
  prior = read("#{base}/#{reader}-focus.json").fetch(2)
  reports = [prior,*read("#{dir}/#{reader}-verified.json")]
  raise unless reports.length == 5
  reports.each_with_index.map do |r,i|
    raise unless r["calls"].map(&:first).tally == prior["calls"].map(&:first).tally
    calls = index(r)
    raise unless calls.values.count("typed") == [313,310,303,311,310].fetch(i)
    raise unless r["entries"].size == [0,2,21,2,0].fetch(i)
    if i == 1
      delta = prior["calls"] - r["calls"]
      raise unless delta.map { _1.first.last }.sort == %w[cents cents to_s]
    end
    [calls,r["entries"].sort]
  end
end
raise unless all.first == all.last
{"checked"=>[127,[]],"lostOrder"=>[125,[0,2,3,4]],"lostLineItem"=>[127,[1]],
 "lostslot"=>[126,[2]],"lostcents"=>[125,[3,4,7]],"lostcast"=>[123,[0,1,2,3,4,5,7]],"lostdeserialize"=>[122,[0,1,2,3,4,6,8,9]],"lostungrouped"=>[125,[8,9]],"lostextension"=>[126,[8]],"lostcustomer"=>[126,[9]],"lostsku"=>[127,[4]]}.each do |stage,(count,gaps)|
  m = read("#{dir}/#{stage}/manifest.json")
  raise unless m["summary"].values_at("typed","slots","methods") == [count,136,81]
  raise unless m["plans"].each_index.select { !m["plans"][_1]["type"] } == gaps
end
puts "Matched general, withdrawal and protocol arms"
