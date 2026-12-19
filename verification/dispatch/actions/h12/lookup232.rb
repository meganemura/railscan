# A per-site boot observation. Closure and stability are separate assumptions.
module Lookup232
  module_function
  def observe(hosts, name, core)
    hosts.uniq.map do |host|
      chain = host.ancestors
      target = host.instance_method(name)
      prefix = chain.take_while { |mod| !mod.equal?(target.owner) } + [target.owner]
      {host:,prefix:,target:,visibility:host.private_method_defined?(name) ? :private : :other,
       matches:target.owner.equal?(core.owner) && core.owner.instance_method(name)==core &&
         target.original_name==core.original_name}
    rescue NameError
      {host:,matches:false}
    end
  end

  def valid?(snapshot, hosts, core, closed:, stable:, lexical:)
    closed && stable && lexical && !hosts.empty? &&
      snapshot.all? { |r| r[:matches] && r[:visibility]==:private } &&
      snapshot == observe(hosts,core.name,core)
  end
end

if __FILE__==$0
  core=Kernel.instance_method(:raise) # trusted clean baseline required
  parent=Class.new do
    def arm(x) = x ? 3 : raise("bad")
  end
  child=Class.new(parent)
  other=Class.new
  hosts=[parent,child]
  first=Lookup232.observe(hosts,:raise,core)
  second=Lookup232.observe([other],:raise,core)
  valid=->(snap,rs,**opts) {
    Lookup232.valid?(snap,rs,core,**{closed:true,stable:true,lexical:true}.merge(opts))
  }
  raise unless valid.call(first,hosts)
  raise if valid.call(first,hosts,closed:false) || valid.call(first,hosts,lexical:false)
  raise if valid.call(first,hosts+[other])
  child.class_eval { private; def raise(*) = "shadow" }
  raise unless child.new.arm(false)=="shadow"
  raise if valid.call(first,hosts) || valid.call(Lookup232.observe(hosts,:raise,core),hosts)
  raise unless valid.call(second,[other])
  child.send(:remove_method,:raise)
  raise unless valid.call(first,hosts)
  child.prepend(Module.new { private; def raise(*) = :overridden })
  raise if valid.call(first,hosts)
  raise unless child.new.arm(false)==:overridden && valid.call(second,[other])
  puts "shadow / removal / prepend / independent site OK"
end
