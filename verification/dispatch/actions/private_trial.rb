require_relative "private_values"
src=File.binread("#{ARGV.fetch(0)}/extras/sponge.rb")
check=->(s){ body_summary(Prism.parse(s).value) }
raise unless check.call(src)
["limit - 1","r.body = body","return nil"].zip(["limit","r.body = 1","return 1"]).each do |old,change|
  raise if check.call(src.sub(old,change))
end
# Nothing is fetched. Exercise the assumed failure boundary with fake input.
class Demo
  def show(bytes)
    raise ArgumentError unless bytes
    consume(bytes)
  end
  private
  def consume(x)
    x.class
  end
end
demo=Demo.new
raise unless demo.show("abc")==String
begin
  demo.show(nil)
  raise
rescue ArgumentError
end
raise unless demo.send(:consume,7)==Integer
# An externally supplied object can also complete the nominally Story-only Array path.
class Refill
  def refill(record)
    return unless record
    values=record.topic_id ? [] : [record]
    values.each { |s| next if s.skip }
  end
end
external=Struct.new(:topic_id,:skip).new(nil,true)
raise unless Refill.new.refill(external)==[external]
