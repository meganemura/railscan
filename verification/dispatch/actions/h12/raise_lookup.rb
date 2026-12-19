# Run in a plain Ruby process before loading any fixture code.
native=Kernel.instance_method(:raise)
abort unless native.owner.equal?(Kernel) && native.source_location.nil? && Kernel.private_instance_methods(false).include?(:raise)
lookup=lambda do |receiver|
  method=Kernel.instance_method(:method).bind_call(receiver,:raise)
  method.owner.equal?(Kernel) && Kernel.instance_method(:raise)==native
end
base=Class.new do
  def outcome
    raise "stop"
    :continued
  end
end
other=Class.new(base)
x,y,z=base.new,other.new,base.new
receivers=[x,y,z]
probe=lambda do
  receivers.map do |r|
    matched=lookup.call(r)
    result=begin r.outcome; rescue RuntimeError; :raised; end
    [matched,result]
  end
end
samples=[probe.call]
x.define_singleton_method(:raise){|*|nil}
samples<<probe.call
other.prepend(Module.new{def raise(*) = nil})
samples<<probe.call
# Owner and source location alone do not detect a C method alias.
Kernel.module_eval{alias_method :raise, :Array}
begin
  after=Kernel.instance_method(:raise)
  abort "unexpected control" unless after.owner==native.owner && after.source_location==native.source_location
  samples<<probe.call
ensure
  Kernel.module_eval{define_method(:raise,native);private :raise}
end
samples<<probe.call
expected=[[true,true,true],[false,true,true],[false,false,true],[false,false,false],[false,false,true]]
abort samples.inspect unless samples.map{|s|s.map(&:first)}==expected
p samples
