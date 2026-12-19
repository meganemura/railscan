class YieldProbe
  def initialize(items,count)
    @items=items
    @count=count
  end

  def each
    raise "already traversed" if @looped
    @looped=true
    @count.times do |i|
      yield @items[i]
    end
  end
end

raise unless YieldProbe.new([],0).each==0
begin
  YieldProbe.new([1],1).each
  raise "missing block accepted"
rescue LocalJumpError
end
probe=YieldProbe.new([1],2)
seen=[]
result=probe.each { |value| seen << value; :ignored }
raise unless result==2 && seen==[1,nil]
begin
  probe.each { raise "unexpected yield" }
  raise "second traversal accepted"
rescue RuntimeError => e
  raise unless e.message=="already traversed"
end
raise unless YieldProbe.new([1],1).each { break "external" }=="external"
items=[1,2]
got=[]
YieldProbe.new(items,2).each { |v| got << v; items[1]="replacement" }
raise unless got==[1,"replacement"]
puts "zero, absent block, completion, repeated invocation, nonlocal exit and alias mutation checked"
