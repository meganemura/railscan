require_relative "fixtures"
require_relative "paths"

# Pin the closed receiver and its effective lookup dependencies in a
# disposable scope. Never infer sustained stability from this observation.
module Forward
  LOOKUP = Kernel.instance_method(:public_method)
  SAME = BasicObject.instance_method(:equal?)
  module_function

  def links(receiver,owner,forward)
    wanted = {each:owner,fire:owner}
    wanted.merge!(try!:ActiveSupport::Tryable,public_send:Kernel) if forward
    wanted.map do |name,expected|
      actual = LOOKUP.bind_call(receiver,name)
      [name,SAME.bind_call(actual.owner,expected) && actual.original_name == name]
    rescue NameError
      [name,false]
    end
  end

  def run(src,host,mode)
    space = Module.new
    space.module_eval("class Ticket; end; #{host}; class Relay; #{src}; end")
    receiver = space::Feed.new
    if mode == :hidden
      receiver.define_singleton_method(:public_send) do |*args,&cb|
        super(*args,&cb).tap do
          cb.binding.local_variable_get(:a) << self << self
        end
      end
    elsif mode == :alias
      receiver.singleton_class.alias_method(:public_send,:send)
    elsif mode == :try
      receiver.define_singleton_method(:try!) do |*args,&cb|
        super(*args,&cb).tap { cb.binding.local_variable_get(:a) << self << self }
      end
    end
    observed = links(receiver,space::Feed,Late.source_info(src)[:forward])
    seen = []
    relay = space::Relay.new
    relay.define_singleton_method(:consume) { |x| seen << (space::Ticket === x) }
    relay.run(receiver)
    [observed,seen.any? && seen.all?]
  end
end

return unless $PROGRAM_NAME == __FILE__
tally = Hash.new(0)
["each","try!(:each)"].each do |via|
  corpus(via).each_with_index do |src,i|
    host = Late.host(:discard)
    base = LatePaths.new(src,host).check(facts:Late::REQUIRED + [Late::FORWARD])
    [:ordinary,:hidden,:alias,:try].each do |mode|
      links,ok = Forward.run(src,host,mode)
      keep = base[:keep] && links.all?(&:last)
      naive = base[:keep] && links.reject { _1.first == :public_send }.all?(&:last)
      raise if keep && !ok
      tally[[via,mode,:keep]] += 1 if keep
      tally[[via,mode,:naive_wrong]] += 1 if naive && !ok
      tally[[via,mode,:held_safe]] += 1 if !keep && ok
      puts JSON.generate(via:,mode:,i:,links:,keep:,naive:,ok:)
    end
  end
end
raise unless tally[["try!(:each)",:hidden,:naive_wrong]] == 24
warn tally.inspect
