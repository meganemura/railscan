require "active_support"
require "active_support/lazy_load_hooks"
require "active_support/test_case"
h=Module.new.extend(ActiveSupport::LazyLoadHooks)
events=[]
a=Module.new
b=Object.new
registry=h.on_load(:example){events<<self; 42}
raise unless events.empty? && registry.is_a?(Array)
h.run_load_hooks(:example,a)
h.run_load_hooks(:example,b)
raise unless events==[a,b]
caller_self=self
second=h.on_load(:example,yield:true,run_once:true){|x|events<<[self,x];:ignored}
raise unless registry.equal?(second) && events.last==[caller_self,a] && events.size==3
h.run_load_hooks(:example,b)
raise unless events.size==4 && events.last==b
begin
  h.on_load(:example){raise ArgumentError}
  raise "no unwind"
rescue ArgumentError
  raise unless registry.size==2
end
# Reusing the same proc under a once-key can suppress a subsequent non-once registration.
p1=proc{events<<:repeated}
h.on_load(:example,run_once:true,&p1)
h.on_load(:example,&p1)
raise unless events.count(:repeated)==1
registry.last.last[:yield]=:other
raise unless second.last.last[:yield]==:other
parent=Class.new(ActiveSupport::TestCase)
child=Class.new(parent)
seen=[]
[parent.setup{seen<<:setup},parent.teardown{seen<<:teardown}].each do |result|
  raise result.inspect unless result.is_a?(Array) && result.include?(parent) && result.include?(child)
end
raise unless seen.empty?
obj=child.new("example")
obj.run_callbacks(:setup){}
obj.run_callbacks(:teardown){}
raise unless seen==[:setup,:teardown]
