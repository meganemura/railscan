require_relative "proof"
require "active_support/core_ext/object/try"

RESULTS = ["a","b","a << Ticket.new","b.push(Ticket.new)","a.dup","a << Ticket.new; nil",
           "nil","next a","next a.dup","other ? b : nil","[a]","[a.dup]"]
def corpus(call)
  RESULTS.product(["","a=[Ticket.new];"],["","a.pop; a << Ticket.new;"]).map do |expr,reset,after|
    "def run(other); a=[Ticket.new]; b=a; other.#{call} { |x| #{expr} }; #{reset} #{after} other.fire; a.each { |x| consume(x) }; end"
  end
end

def exercise(src,host)
  space = Module.new
  space.module_eval("class Ticket; end; #{host}; class Relay; #{src}; end")
  relay = space::Relay.new
  seen = []
  relay.define_singleton_method(:consume) { |x| seen << (x.instance_of?(space::Ticket) ? :ticket : :outside) }
  relay.run(space::Feed.new)
  seen
end
