require_relative "selector_shape"
good=["send(x)","self.send(x)","send(x.first)","send(x.shift(*xs))"]
bad=["send(*xs)","send(x, *xs)","send(x, k: 1)","send(**xs)","send(k: x)",
 "method(x)","public_method(x)","define_method(x)","alias_method(x,y)",
 "self&.send(x)","send(x) {}","send(x,&y)","send(...)","send(:fixed)"]
(good+bad).each do |exp|
  text="def choose(x,...); #{exp};end"
  t=Prism.parse(text)
  raise exp unless t.success?
  call=t.value.statements.body.first.body.body.first
  raise exp unless (SelectorShape.read(call)==:implicit)==good.include?(exp)
end
class BindingProbe
  def pack(x)=x
  def through_splat(*xs)=send(*xs)
  def through_method(n)=method(n).call(2)
  def through_nested(x)=send(x.first)
end
p=BindingProbe.new
raise unless p.through_splat(:pack,1)==1 && p.through_method(:pack)==2
begin
  p.through_nested([:pack,1])
  raise
rescue ArgumentError
end
puts "ok"
