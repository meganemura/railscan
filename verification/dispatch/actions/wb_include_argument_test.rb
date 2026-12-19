events=[]
hooks=Array.new(3) do |i|
  Module.new do
    define_singleton_method(:included) do |host|
      events << [i,host]
      raise "later" if i==0
    end
  end
end
base=Class.new
begin
  base.include(*hooks)
rescue RuntimeError => e
  raise unless e.message=="later"
end
raise unless events==[2,1,0].map{|i|[i,base]}
child=Class.new(base)
raise unless events.size==3
child.include(hooks[1])
raise unless events.last==[1,child]
hooks[1].included(nil)
raise unless events.last==[1,nil]
exceptional=Module.new
exceptional.define_singleton_method(:append_features){|_|raise "early"}
before=events.size
begin
  base.include(hooks[1],exceptional)
rescue RuntimeError => e
  raise unless e.message=="early"
end
raise unless events.size==before
puts "order, late failure, inheritance, reinclude, direct hook, early failure ok"
