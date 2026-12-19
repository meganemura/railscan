# Exercise setup and teardown on real test instances without loading an app.
require "active_support"
require "active_support/test_case"
class PairLifecycle < ActiveSupport::TestCase
  attr_reader :events
  attr_accessor :mode
  setup do
    @events=[[:setup,object_id]]
    raise "early" if mode==:early
    @saved={a:"x"}.values_at(:a,:b)
    raise "late" if mode==:late
  end
  teardown do
    @events<<[:teardown,object_id]
    accept(*@saved)
  end
  def accept(a=:absent,b=:absent)
    @events<<[:arity,[a,b].count{|x|x!=:absent}]
  end
  def exercise
    @events<<[:body,object_id]
    @saved<<nil if mode==:growth
    @saved=nil if mode==:reset
    assert true
  end
end
{normal:2,early:0,late:2,reset:0,growth:nil}.each do |mode,arity|
  host=PairLifecycle.new(:exercise)
  host.mode=mode
  result=host.run
  events=host.events
  raise unless events.include?([:teardown,host.object_id])
  raise unless events.assoc(:arity)&.last==arity
  raise unless events.include?([:body,host.object_id])==![:early,:late].include?(mode)
  failures=result.failures.map{|f|f.error.class}
  expected={early:[RuntimeError],late:[RuntimeError],growth:[ArgumentError]}.fetch(mode,[])
  raise failures.inspect unless failures==expected
  p [mode,arity,failures]
end
