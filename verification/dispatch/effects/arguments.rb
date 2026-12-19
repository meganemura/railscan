require_relative "replay"
fixture("effects2/array_effect_cases.rb","422d384dc0933b23816478c3ec570cb354768305")
require_relative "../../../tmp/effects2/array_effect_cases"
totals = Hash.new(0)
ArrayEffectCases.probes.each do |name,code|
  src = "class ParcelTicket;end\nclass Relay; def start(other); #{code}; end; end"
  p = EffectPath.new(table(src)).run(:start,:external)
  seen = p[:events].select { _1.first == :observe }.map(&:last)
  raise [name,p[:gap]].inspect unless [:normal,seen] == runtime(src,:start,:external) && !p[:gap]
  keep = report(src,name,[p],:ParcelTicket)
  raise unless keep == !seen.include?(:external)
  totals[keep] += 1
end
warn totals.inspect
raise unless totals == {true => 13, false => 17}
