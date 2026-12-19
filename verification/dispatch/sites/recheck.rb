require_relative "gate"
require_relative "../late/fixtures"
require_relative "../late/unit"
require_relative "../late/scope_gate"

def verify(src)
  ClosedUnit.check(src,premises:ClosedUnit::PREMISES)
end

counts = Hash.new(0)
corpus("each").each_with_index do |src,i|
  paths = Late::HOSTS.keys.to_h { [_1,ClosedUnit.render(src,Late.host(_1))] }
  [:immediate,:delayed,:replay,:discard].each do |kind|
    args = {site:[i,kind],epoch:1,closed:true,roots:[kind],inputs:{kind=>paths[kind]}}
    first = DispatchGate.check(**args,&method(:verify))
    counts[:total] += 1
    unless first[:keep]
      counts[:held] += 1
      next
    end
    counts[:kept] += 1
    extra = args.merge(epoch:2,roots:[kind,:binding],inputs:args[:inputs].merge(binding:paths[:binding]))
    raise if DispatchGate.current?(first,**extra,&method(:verify))
    raise if DispatchGate.check(**extra,&method(:verify))[:keep]
    raise if DispatchGate.check(**extra.merge(inputs:args[:inputs]),&method(:verify))[:keep]
    raise if DispatchGate.check(**args.merge(closed:false),&method(:verify))[:keep]
    # Repair the added entry, retaining its identity in the inventory.
    fixed = extra.merge(epoch:3,inputs:extra[:inputs].merge(binding:paths[:discard]))
    current = DispatchGate.check(**fixed,&method(:verify))
    raise unless current[:keep] && DispatchGate.current?(current,**fixed,&method(:verify))
    raise if DispatchGate.current?(first,**args.merge(epoch:3),&method(:verify))
    counts[:recovered] += 1
  end
  # Quantify over every supported shape of the later writer.
  cases = {}
  [:immediate,:delayed,:replay].product([1,2,3],[true,false]).each_with_index do |(kind,n,unwrap),j|
    host = Late.host(kind).sub("result << self << self","result"+" << self"*n)
    host = host.sub("result = result.first if result.first.is_a?(Array); ","") unless unwrap
    cases[j] = ClosedUnit.render(src,host)
  end
  all = DispatchGate.check(site:i,epoch:1,roots:(0...18).to_a,closed:true,inputs:cases,&method(:verify))
  counts[:joint] += 1 if all[:keep]
  puts JSON.generate(all)
end
warn counts.inspect
raise unless counts == {total:192,kept:142,held:50,recovered:142,joint:26}
