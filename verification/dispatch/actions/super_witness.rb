# In-process boot observations only. Never restore a live witness from JSON.
class SuperWitness
  attr_reader :reason

  def initialize(receiver_class, defining_owner, selector, expected_owner)
    @receiver_class,@defining_owner,@selector,@expected_owner=receiver_class,defining_owner,selector,expected_owner
    @original=observe
    @reason=:initial_mismatch unless matches?(@original)
  end

  def observe
    method=Module.instance_method(:instance_method).bind_call(@receiver_class,@selector)
    chain=[]
    while method
      # Repeated owners from include/prepend are ambiguous for a lexical super.
      return if chain.size>=256 || chain.any? { _1.owner.equal?(method.owner) }
      chain << method
      method=method.super_method
    end
    i=chain.index { _1.owner.equal?(@defining_owner) }
    return unless i && chain[i+1]
    owners=Module.instance_method(:ancestors).bind_call(@receiver_class)
    stop=owners.index { _1.equal?(chain[i+1].owner) }
    return unless stop && owners.count { _1.equal?(@defining_owner) }==1
    prefix=owners.take(stop+1)
    visibility=prefix.map do |mod|
      %i[public_instance_methods protected_instance_methods private_instance_methods].find do |op|
        Module.instance_method(op).bind_call(mod,false).include?(@selector)
      end
    end
    {methods:chain.take(i+2),prefix:,visibility:}
  rescue NameError
    nil
  end

  def matches?(s)
    s && s[:methods].last.owner.equal?(@expected_owner) &&
      s[:methods].all? { _1.name==@selector && _1.original_name==@selector }
  end

  def current?(klass)
    return false if @reason
    now=observe
    @reason=if !klass.equal?(@receiver_class)
      :receiver_changed
    elsif !matches?(now)
      :lookup_changed
    elsif now[:prefix].map(&:object_id)!=@original[:prefix].map(&:object_id)
      :prefix_changed
    elsif now[:visibility]!=@original[:visibility]
      :visibility_changed
    elsif now[:methods]!=@original[:methods]
      :definition_changed
    end
    !@reason
  end

  def report
    {receiver:@receiver_class.name,selector:@selector,expected:@expected_owner.name,
     visibility:@original&.fetch(:visibility),prefix:@original&.fetch(:prefix)&.map(&:name),
     methods:@original&.fetch(:methods)&.map { |m| [m.owner.name,m.original_name,m.source_location] },
     reason:@reason,observed_only:true,complete:false,rename:false,
     assumptions:["ordinary instance send without refinement or singleton interception",
       "same process under quiescent mutation, repeat check at use; bodies and contracts need separate dependencies"]}
  end
end
