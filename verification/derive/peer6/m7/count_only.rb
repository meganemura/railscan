require_relative "vote_read"
class HistogramConsumer
  def next_count = last_count&.succ
end
class Money
end
out = ARGV.fetch(0)
sig = File.read("#{out}/next.rbs")
decls = RBS::Parser.parse_signature(sig).last
raise unless decls.one? && decls.first.name.to_s == "::HistogramConsumer"
raise unless decls.first.members.map { |m| [m.kind,m.name,m.overloads.map { |b| b.method_type.to_s }] } ==
  [:last_count,:next_count].map { |n| [:instance,n,["() -> ::Integer?"]] }
keys = [Money.new,nil,false,"x"]
total = 0
(0..3).each do |size|
  keys.repeated_permutation(size) do |input|
    consumer = HistogramConsumer.new(input)
    expected = input.empty? || input.uniq.size < size ? nil : 2
    raise unless consumer.next_count == expected
    if pair = consumer.rows&.last
      pair[0] = Money.new
      raise unless consumer.next_count == expected
      pair[1] = "a"
      raise unless consumer.next_count == "b"
    end
    total += 1
  end
end
p total
