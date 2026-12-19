require_relative "prior"
require_relative "callback"

class PollHarness
  class ParcelTicket; end
  def register(cb) = @cb = cb
  def consume(x) = @foreign ||= !x.is_a?(ParcelTicket)
  def poll
    throw :cut if (@calls += 1) > 40
    @schedule.call(@calls).times { @cb.call(:outside) }
  end
  def check(schedule)
    @foreign = false
    @calls = 0
    @schedule = schedule
    catch(:cut) { run(:outside); return @foreign ? :external : :safe }
    :budget
  end
end

stats = Hash.new(0)
examples = {}
flips = 0
CASES.each_with_index do |code,i|
  ["a.method(:<<)", "b.method(:<<)", "->(v) { b << v }", "b.method(:<<)", "->(v) { b << v }"].each_with_index do |cb,k|
    src = "def run(other); #{code.sub('b=[ParcelTicket.new]; ', "b=[ParcelTicket.new]; register(#{cb}); ").sub(/b = [ab]/,'poll; \\0; poll')}; end"
    proof = Callback.analyze(src,closed:true)
    raise src unless proof[:states]
    raise if Callback.analyze(src)[:keep] || Callback.analyze(src.sub("poll;", "yield;"),closed:true)[:keep]
    PollHarness.class_eval(src)
    schedules = [->(_){0},->(x){x==1 ? 1 : 0},->(x){x==2 ? 1 : 0},->(x){x<=4 ? 2 : 0},->(_){1}]
    outcomes = schedules.map { PollHarness.new.check(_1) }
    raise unless outcomes.first == {safe: :safe,limit: :budget,foreign: :external}.fetch(BASE[i].first)
    flips += 1 if outcomes[1,2] == [:safe,:external]
    raise [i,k].inspect if proof[:keep] && outcomes.uniq != [:safe]
    raise unless !outcomes.include?(:external) || proof[:gaps].include?(:external) || proof[:gaps].include?(:budget)
    next if k > 2
    stats[proof[:gaps]] += 1
    examples[proof[:gaps]] ||= [i,k,src,proof]
    puts JSON.generate(i:,k:,outcomes:,sha:proof[:sha],keep:proof[:keep],gaps:proof[:gaps],states:proof[:states].size)
  end
end
warn [stats,flips].inspect
raise unless flips == 376
File.write("tmp/schedule_examples.json",JSON.generate(examples.values))
