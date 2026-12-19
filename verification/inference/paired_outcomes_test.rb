require_relative "paired_outcomes"

def typed(type)
  [["typed",["::N#f"],type]]*2
end

def reject(message)
  yield
  raise "accepted invalid input"
rescue RuntimeError => e
  raise unless e.message==message
end

old = {1=>typed("untyped")}
a = {1=>typed("::Integer")}
b = {1=>typed("::Float")}
cases = {i:a,f:b}
rows = PairedOutcomes.merge(old,cases,[:i,:f])
raise unless rows.one? && rows.first[:results]==["::Integer","::Float"]
reject("uncovered outcome") { PairedOutcomes.merge(old,{i:a},[:i,:f]) }
reject("different positions") { PairedOutcomes.merge(old,{i:a,f:{}},[:i,:f]) }
reject("arm lost result") { PairedOutcomes.merge(a,{i:a,f:old},[:i,:f]) }
raise unless PairedOutcomes.merge(old,{i:a,f:{1=>[a[1].first,b[1].first]}},[:i,:f]).empty?

r = {"path"=>"a.rb","sha"=>"abc","left"=>["unmatched"],"right"=>[],"pairs"=>[]}
raise if PairedOutcomes.coverage([r])==PairedOutcomes.coverage([r.merge("left"=>[])])
reject("duplicate file") { PairedOutcomes.coverage([r,r]) }
