require_relative "fixtures"
require_relative "unit"

premises = ClosedUnit::PREMISES + [Late::FORWARD]
counts = Hash.new(0)
["each","try!(:each)"].each do |send_name|
  corpus(send_name).each_with_index do |caller_src,i|
    Late::HOSTS.each_key do |kind|
      host = Late.host(kind)
      src = ClosedUnit.render(caller_src,host)
      receipt = ClosedUnit.check(src,premises:)
      space = Module.new
      result = space.module_eval(src)
      valid = result.any? && result.all? { |x| space::Ticket === x }
      raise [kind,i,receipt[:gaps]].inspect unless valid == receipt[:keep]
      counts[valid] += 1
      puts JSON.generate(receipt.merge(i:,kind:))
      next unless valid
      raise unless ClosedUnit.valid?(receipt,src,premises:)
      modified = receipt.merge(path:receipt[:path].merge(events:[]))
      raise if ClosedUnit.valid?(modified,src,premises:)
      receipt[:required].each do |obligation|
        raise if ClosedUnit.valid?(receipt,src,premises:premises-[obligation])
      end
      [
        src + "Relay.new.run(unknown)\n",
        src.sub("Feed.new","input"),
        src.sub("class Feed;", "class Feed; def public_send(*a,&b); super; end;"),
        src.sub("other.fire;", "other.define_singleton_method(:marker) { nil }; other.fire;"),
        src.sub("other.fire;", "other.fire; unknown;"),
        src.sub("class Ticket;", "class Ticket; def initialize; yield; end;"),
        src.sub("item; end","item; binding; end")
      ].each do |mutant|
        raise if ClosedUnit.valid?(receipt,mutant,premises:) || ClosedUnit.check(mutant,premises:)[:keep]
        counts[:rejected] += 1
      end
    end
  end
end
warn counts.inspect
