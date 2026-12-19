entries = {}
writes = (1..3).to_a.product(%w[a b],%w[a b],%w[a b],%w[a b],(1..3).to_a,[true,false]).map do |size,source,dest,guard,bind,n,early|
  edit = "b = #{bind}"
  push = "#{dest} << other if #{guard}.length == #{n}"
  body = early ? "#{edit}; #{push}" : "#{push}; #{edit}"
  "a=[#{Array.new(size,'ParcelTicket.new').join(',')}]; b=[ParcelTicket.new]; #{source}.each { |x| #{body} }"
end
reads=["a.each { |x| consume(x) }","b.each { |x| consume(x) }"]
writes.product(reads).each_with_index { |(write,read),i| entries[:"probe_#{i}"] = "a = [ParcelTicket.new]; #{write}; #{read}" }
CASES = entries.values.freeze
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

class Once < Harness
  def deliver(b)
    return if @delivered
    @delivered = true
    fire(b)
  end
end
