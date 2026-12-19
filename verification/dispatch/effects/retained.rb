require_relative "prior"

# Resolve only the reviewed registrations below. Method binds a receiver,
# Proc reads a live local cell, nested containers retain their actual slot.
MODES = %i[quiet method_a method_b proc_b nested_b refreshed_b].freeze
class Harness
  class ParcelTicket; end
  def register(a,b,reader)
    @box = [[b]]
    @callback = case @mode
    when :quiet then -> {}
    when :method_a then a.method(:<<)
    when :method_b then b.method(:<<)
    when :proc_b then ->(v) { reader.call << v }
    when :nested_b, :refreshed_b then ->(v) { @box.first.first << v }
    end
  end
  def fire(b)
    @box.first[0] = b if @mode == :refreshed_b
    @mode == :quiet ? @callback.call : @callback.call(:injected)
  end
  def step
    throw :limit, :limit if (@steps += 1) > 20
  end
  def consume(x) = @seen << (ParcelTicket === x ? :token : x)
  def exercise(i,mode)
    @mode, @steps, @seen = mode, 0, []
    catch(:limit) { public_send("run#{i}",:external); @seen }
  end
end

def instrument(code,i)
  code = code.sub("b=[ParcelTicket.new]; ", "b=[ParcelTicket.new]; register(a,b,-> { b }); ")
             .sub("}; ", "}; fire(b); ").gsub("{ |x|", "{ |x| step;")
  raise unless code.include?("fire(b)") && code.include?("register(")
  "def run#{i}(other); #{code}; end"
end

def bindings(events)
  env = {}
  before = nil
  events.each_with_index do |e,i|
    case e.first
    when :bind then env[e[4]] = [e[5].fetch(:ref), i]
    when :begin
      return [before,env,e[4]] if before
      before = env.dup
    end
  end
  raise "missing read"
end

return unless $PROGRAM_NAME == __FILE__
counts = Hash.new { |h,k| h[k] = Hash.new(0) }
CASES.each_with_index do |code,i|
  src = instrument(code,i)
  Harness.class_eval(src)
  status,old,current,events = BASE[i]
  if status == :limit
    MODES.each { |mode| raise unless Harness.new.exercise(i,mode) == :limit }
    puts JSON.generate(id:i,hold:"limit")
    next
  end
  entry,exit_env,read = bindings(events)
  observed = events.select { _1.first == :observe }.map { _1.last == :external ? :external : :token }
  misses = old && status == :foreign
  MODES.each do |mode|
    route = case mode
    when :quiet then []
    when :method_a then [:bound, *entry.fetch(:a)]
    when :method_b then [:bound, *entry.fetch(:b)]
    when :proc_b then [:cell, *exit_env.fetch(:b)]
    when :nested_b then [:outer,:inner,:initial_slot,*entry.fetch(:b)]
    when :refreshed_b then [:outer,:inner,:updated_slot,*exit_env.fetch(:b)]
    end
    hit = !route.empty? && route[-2] == read
    expected = hit ? observed + [:injected] : observed
    actual = Harness.new.exercise(i,mode)
    raise [i,mode,actual,expected].inspect unless actual == expected
    keep = current && !hit
    raise unless keep == actual.all? { _1 == :token }
    counts[mode][keep ? :keep : :hold] += 1
    counts[mode][:new_foreign] += 1 if current && hit
    counts[mode][:overlap26] += 1 if misses && hit
    counts[mode][:flips] += 1 if current && hit && entry[:b].first != exit_env[:b].first
    puts JSON.generate(id:i,sha:Digest::SHA256.hexdigest(src),mode:,route:,read:,misses:,hit:,keep:,
      initial:entry,final:exit_env,source_writes:events.filter_map { |e| e.last if e.first == :yield && e[4] == read })
  end
end
warn counts.inspect
