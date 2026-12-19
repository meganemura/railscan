require_relative "core_trace"
method=Time.instance_method(:initialize)
groups=[[],[2024],[2012,7,3],["2024-01-01 00:00:00"]]
groups.each do |args|
  evidence=[]
  rows=[{},{precision:9},{in:nil},{in:nil,precision:9}].map do |kw|
    trace=TracePoint.new(:call) do |tp|
      evidence<<method.parameters.map { |_,k| tp.binding.local_variable_get(k) }
    end
    trace.enable(target:method){Time.new(*args,**kw)}
    supplied=kw.empty? ? args : args+[kw]
    probe(Time,:initialize,supplied){Time.new(*args,**kw)}.last(2)
  end
  raise unless evidence.length==4 && evidence.uniq.one?
  expected=args.first.is_a?(String) ? [[true,true]]*4 : [[false,true],[false,false]]*2
  raise unless rows==expected
  p [args,rows]
end
