require_relative "document_array"
image = DocumentArray.image("::document_value")
raise if DocumentArray.image("untyped") || DocumentArray.image("::document_value | ::Time")
raise if DocumentArray.image("::Array[untyped]")
samples = [nil,1,1.0,"ok",true,false,[],[1],[1,"x"],{},{"k"=>nil},{"k"=>[1],"b"=>true}]
samples.each do |x|
  key = case x
  when nil then "nil"
  when true,false then "bool"
  when Hash then DocumentArray::H
  when Array then DocumentArray::A
  else "::#{x.class}"
  end
  low,high,rbs,rule = image.fetch(key)
  RBS::Parser.parse_type(rbs,require_eof:true)
  result = Array(x)
  raise unless result.length>=low && (!high || result.length<=high)
  case rule
  when "identity" then raise unless result.equal?(x)
  when "pairs" then raise unless result==x.to_a && result.to_h==x
  when "empty" then raise unless result.empty?
  when "singleton" then raise unless result==[x]
  else raise
  end
end
p [samples.size,samples.count { Array(_1).size!=1 }]
