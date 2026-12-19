# frozen_string_literal: true
require_relative "normal_tail_graph"

# Simulate closed dispatch. A unique name in source alone is insufficient.
def sites(rows,seed)
  rows.values.filter_map do |row|
    call = NormalTailGraph.tail(row)
    next unless Prism::CallNode === call
    key = seed[[row[:key].first,call.receiver&.slice]]
    next unless key
    [NormalTailGraph.site(row,call),{complete:true,targets:[[*key,call.name]],
      dependencies:["boot resolves receiver including overrides, arguments and all normal dispatch"]}]
  end.to_h
end
src = <<~CODE
  class A
    def run(x) = B.put(x)
    def loop1 = loop2
    def loop2 = loop1
  end
  class B
    def self.put(x) = true
  end
  class C
    def self.put(x) = nil
  end
CODE
rows = NormalTailGraph.index({"demo.rb"=>src})
edges = sites(rows,{["A","B"]=>["B",:singleton],["A",nil]=>["A",:instance]})
result = NormalTailGraph.solve(rows,edges)
raise unless result.size == 3 && result.fetch(["A",:instance,:run])[:types] == ["true"]
edge = edges.values.find { _1[:targets].first.last == :put }
edge[:targets] << ["C",:singleton,:put]
raise unless NormalTailGraph.solve(rows,edges).fetch(["A",:instance,:run])[:types] == ["true","nil"]
edge[:targets] << ["D",:singleton,:put]
raise unless NormalTailGraph.solve(rows,edges).size == 2
if ARGV.first
  paths = %w[inactive_user keystore user].map { |file| File.join(ARGV.first,"app/models/#{file}.rb") }
  all = NormalTailGraph.index(paths.to_h { [_1,File.read(_1)] })
  keys = [["Keystore",:singleton,:put],["User",:instance,:refresh_counts!],
    ["InactiveUser",:singleton,:refresh_counts!],["InactiveUser",:singleton,:disown!],
    ["InactiveUser",:singleton,:disown_all_by_author!]]
  rows = all.slice(*keys)
  edges = sites(rows,{["User","Keystore"]=>["Keystore",:singleton],
    ["InactiveUser","inactive_user"]=>["User",:instance],["InactiveUser",nil]=>["InactiveUser",:singleton]})
  base = NormalTailGraph.solve(rows,{})
  full = NormalTailGraph.solve(rows,edges)
  raise unless base.size == 1 && full.size == 5 && full.values.all? { _1[:types] == ["true"] }
  drops = edges.keys.map { |id| full.size - NormalTailGraph.solve(rows,edges.except(id)).size }
  raise unless drops.sort == [1,1,3,4]
  p [NormalTailGraph.solve(all,{}).size, NormalTailGraph.solve(all,edges).size]
  p [all.size,base.size,full.size,drops]
end
