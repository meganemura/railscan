require_relative "core_trace"
events=[]
def observe(events,label,&block)
  trace=TracePoint.new(:raise,:rescue) do |t|
    if t.raised_exception.is_a?(StopIteration)
      events << [label,t.event,t.method_id,t.raised_exception.result.class.name]
    end
  end
  row=trace.enable { probe(Kernel,:loop,&block) }
  [label,*row.drop(3)]
end
rows=[]
rows<<observe(events,"break"){loop{break 1}}
rows<<observe(events,"explicit"){loop{raise StopIteration}}
rows<<observe(events,"exhaust"){e=[1].each;loop{e.next}}
p rows,events
raise unless rows==[["break","NilClass","Integer",false,false],
                    ["explicit","NilClass","NilClass",false,false],
                    ["exhaust","Array","Array",false,false]]
raise unless events.select { |_,event,_,_| event==:rescue }==
  [["explicit",:rescue,:loop,"NilClass"],["exhaust",:rescue,:loop,"Array"]]
["end",1,false,nil,[1]].each do |result|
  stream=Enumerator.new { |y| y<<1; result }
  items=[]
  got=loop { items<<stream.next }
  raise unless items==[1] && got.equal?(result)
end
