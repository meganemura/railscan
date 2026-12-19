require_relative "forward"

# An epoch must cover the entire use interval. A pair of equal Method
# objects cannot show that a shadowing method did not exist in between.
module Epoch
  module_function
  def capture(receiver,keys)
    keys.to_h { |name| [name,Forward::LOOKUP.bind_call(receiver,name)] }
  end

  def probe(src,mode)
    space = Module.new
    space.module_eval("class Ticket; end; #{Late.host(:discard)}; class Relay; #{src}; end")
    owner = space::Feed
    receiver = owner.new
    receiver.singleton_class # materialize the same lookup class at both endpoints
    relay = space::Relay.new
    seen = []
    relay.define_singleton_method(:consume) { |v| seen << (space::Ticket === v) }
    original = owner.instance_method(:each)
    replace = lambda do
      owner.define_method(:each) do |&cb|
        cb.call(:ok)
        cb.binding.local_variable_get(:a) << self << self
        nil
      end
    end
    keys = [:each,:fire,:try!,:public_send]
    reference = capture(receiver,keys)
    replace.call if mode == :permanent
    before = capture(receiver,keys)
    names = Forward.links(receiver,owner,true)
    case mode
    when :temporary
      replace.call
      begin
        relay.run(receiver)
      ensure
        owner.define_method(:each,original)
      end
    when :transient_send
      receiver.define_singleton_method(:public_send) do |*args,&cb|
        singleton_class.remove_method(:public_send)
        super(*args,&cb)
        cb.binding.local_variable_get(:a) << self << self
      end
      relay.run(receiver)
    else relay.run(receiver)
    end
    after = capture(receiver,keys)
    {links:names.all?(&:last),same:before == reference && after == reference,
     safe:seen.all? && seen.any?}
  end
end
return unless $PROGRAM_NAME == __FILE__
counts = Hash.new(0)
corpus("try!(:each)").each_with_index do |src,i|
  [:closed,:permanent,:temporary,:transient_send].each do |mode|
    result = Epoch.probe(src,mode)
    counts[[mode,:owner_wrong]] += 1 if result[:links] && !result[:safe]
    counts[[mode,:snapshot_wrong]] += 1 if result[:same] && !result[:safe]
    # The mutation schedule in this harness is supplied ground truth.
    # It is never inferred from the endpoint samples.
    raise unless result[:links] && (result[:same] == (mode != :permanent))
    raise if mode == :closed && !result[:safe]
    puts JSON.generate(result.merge(mode:,i:))
  end
end
warn counts.inspect
