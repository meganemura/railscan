require_relative "traffic_flow"
events = [nil,0,0.5,1].product([nil,0,7]).map do |raw,start|
  k = "cache:through"
  Keystore.put(k,start)
  calls = []
  block = proc { |p| calls << p.equal?(block); Keystore.put(k,42); raw }
  first = Keystore.readthrough_cache(k,&block)
  stored = Keystore.value_for(k)
  second = Keystore.readthrough_cache(k,&block)
  expected = start || raw&.to_i
  raise unless first.eql?(start || raw) && stored.eql?(expected) && second.eql?(expected || raw)
  raise unless calls == [true]*(start ? 0 : raw ? 1 : 2)
  [raw,start,first,stored,second,calls]
end
Keystore.put("escape",nil)
escaped = Keystore.readthrough_cache("escape") { break "outside" }
raise unless escaped=="outside" && Keystore.value_for("escape").nil?
File.write("#{ARGV.fetch(2)}/through.json",JSON.generate(events))
p events
