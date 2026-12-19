# One-epoch direct lookup only. No conclusions about alias bodies, super,
# hooks, transitive calls or an unknown receiver population.
module Lookup159
  def self.direct(receiver, selector, writers)
    chain = receiver.singleton_class.ancestors
    current = receiver.method(selector)
    order = chain.index(current.owner)
    return :unknown unless order && current.owner.public_instance_methods(false).include?(selector)
    prefix = chain.take(order+1)
    return :unknown unless writers.all? { |w| Module === w }
    return :may_change unless (prefix & writers).empty?
    :same_head
  rescue NameError, TypeError
    :unknown
  end
end
return unless __FILE__ == $0
base = Class.new { def score = 1 }
mix = Module.new
host = Class.new(base) { include mix }
sibling = Class.new(base)
other = Module.new
x = host.new
raise unless Lookup159.direct(x,:score,[mix])==:may_change
raise unless Lookup159.direct(x,:score,[sibling,other])==:same_head
raise unless Lookup159.direct(x,:score,[nil])==:unknown
mix.define_method(:score) { 2 }
raise unless x.score==2 && sibling.new.score==1
wrapper = Module.new { def score = super + 1 }
host.prepend(wrapper)
raise unless Lookup159.direct(x,:score,[mix])==:same_head
raise unless x.score==3
mix.define_method(:score) { 5 }
raise unless x.method(:score).owner.equal?(wrapper) && x.score==6
# A previously unrelated module becomes earlier in the chain.
other.define_method(:score) { 9 }
host.prepend(other)
raise unless x.score==9 && Lookup159.direct(x,:score,[other])==:may_change
class_side = Module.new
base.define_singleton_method(:count) { 1 }
host.extend(class_side)
raise unless Lookup159.direct(host,:count,[class_side])==:may_change
raise unless Lookup159.direct(host,:count,[base])==:same_head
raise unless Lookup159.direct(host,:count,[base.singleton_class])==:may_change
class_side.define_method(:count) { 2 }
raise unless host.count==2
# Comparing modules only by their own ancestors misses a common host.
a = Module.new { def size = 3 }
b = Module.new
common = Class.new { include a; include b }.new
raise if a.ancestors.include?(b) || b.ancestors.include?(a)
raise unless Lookup159.direct(common,:size,[b])==:may_change
b.define_method(:size) { 4 }
raise unless common.size==4
