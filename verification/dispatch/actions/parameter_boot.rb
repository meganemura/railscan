require_relative "parameter_impact"
module ParameterBoot
  def self.index(methods)
    result=methods.to_h{|m|[[m.owner,m.name],m]}
    raise "ambiguous entry" unless result.size==methods.size
    result
  end

  # Only after extracting both sets of methods and rechecking all calls.
  # No serialized output is trusted to establish a stable execution context.
  def self.plan(old_methods,new_methods,old_calls,new_calls,context_same:)
    old=index(old_methods)
    current=index(new_methods)
    replaced=current.keys.select{|k|old[k]!=current[k]}
    changed=ParameterImpact.delta(new_methods,old_calls,new_calls,stable:context_same.equal?(true))
    dirty=replaced | changed.map{|m|[m.owner,m.name]}
    {erase:(old.keys-current.keys)|dirty,recompute:dirty,keep:current.keys-dirty}
  end
end
