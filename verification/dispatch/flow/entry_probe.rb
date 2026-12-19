# A correct inventory of sends inside the relay does not close its
# entry set. Replay hypothetical edits only in private synthetic scopes.
require_relative "safe_cases"

def execute(text, scenario)
  space = Module.new
  space.module_eval(text)
  foreign = Object.new
  def foreign.stamp = :external
  def foreign.mark = :collision
  base = space::Chain
  relay = base.new
  tracer = TracePoint.new(:call) do |t|
    next unless t.method_id == :carry && t.defined_class == base
    raise unless t.binding.local_variable_get(:payload).equal?(foreign) ||
                 [space::Token, NilClass].include?(t.binding.local_variable_get(:payload).class)
  end
  tracer.enable do
    case scenario
    when :ordinary then relay.start(false, nil)
    when :private_send then relay.__send__(:carry, foreign, false)
    when :bound then relay.method(:carry).call(foreign, false)
    when :alias
      Class.new(base) do
        alias_method :forward, :carry
        public :forward
      end.new.forward(foreign, false)
    when :super
      Class.new(base) do
        define_method(:carry) { |_, _flag| super(foreign, false) }
      end.new.start(false, nil)
    when :singleton
      relay.define_singleton_method(:carry) { |_, _flag| super(foreign, false) }
      relay.start(false, nil)
    end
  end
end

text = specimen(SAFE_CONTROLS.fetch(:bypass).first)
raise unless Flow::Observer.new(text).analyze[:receiver_check] == :conditional
[:ordinary, :private_send, :bound, :alias, :super, :singleton].each do |scenario|
  pair = [text, text.gsub("stamp", "mark")].map { execute(_1, scenario) }
  raise pair.inspect unless pair == (scenario == :ordinary ? [1, 1] : [:external, :collision])
  puts [scenario, pair].inspect
end
