# A key for the pure private parameter decision, not a proof that the
# stream itself is complete. Input objects must be immutable throughout.
require_relative "parameter_boot"
module ParameterEvidence
  P=Sigfactory::Parameters
  def self.dependencies(methods,calls,names,unchecked,direct:)
    index=ParameterBoot.index(methods)
    by_name=calls.group_by(&:name)
    reflected=calls.select{|c|P::BY_NAME.include?(c.name) && !P::PUBLIC_BY_NAME.include?(c.name)}
    literal={}
    dynamic={}
    names.each_with_index do |n,i|
      case n.how
      when "symbol","string" then literal[n.name]||=n
      when "dynamic" then dynamic[n.owner.to_s]||=[i,n]
      end
    end
    index.transform_values do |m|
      next [m] if m.open || m.parameters.none?{|p|P::TYPED_KINDS.include?(p.kind) && p.name}
      owners=m.callers.to_set
      first=m.callers.filter_map{|o|dynamic[o]}.min_by(&:first)&.last
      sent=reflected.find do |c|
        P.by_name_on_any?(c,owners) && !(direct && P.missing_value?(m,c))
      end
      selector=P.called_as(m)
      input=if m.name=="initialize"
        [by_name.fetch(selector,[]),calls.find{|c|P.builds?(c,owners)}]
      else
        [P.reaching(m,by_name),by_name.fetch(selector,[]).find{|c|c.kind!="typed" && [nil,"self"].include?(c.receiver)}]
      end
      [m,literal[m.name],first,sent,unchecked[selector],input]
    end
  end

  def self.check(before,after)
    old,now=[before,after].map{|m,c,n,u,d|dependencies(m,c,n,u,direct:d)}
    dirty=now.keys.select{|k|old[k]!=now[k]}
    decisions=->(snapshot,keys){
      m,c,n,u,d=snapshot
      P.decide(ParameterBoot.index(m).values_at(*keys),c,n,unchecked:u,direct_send:d).group_by{|x|[x.owner,x.method]}
    }
    a=decisions[before,old.keys]
    b=decisions[after,now.keys]
    partial=a.slice(*(now.keys-dirty)).merge(decisions[after,dirty])
    raise "stale decision" unless partial==b
    {dirty:,removed:old.keys-now.keys,count:b.values.flatten.size,
     changed:(a.keys|b.keys).select{|k|a[k]!=b[k]}}
  end
end
