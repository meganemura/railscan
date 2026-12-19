require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
proof=JSON.parse(File.read(out+".json"))
raise unless proof["sites"]==[171,177,191] && proof["applied"].size==2
def doc?(x)
  case x
  when Hash then x.all?{|k,v|String===k && doc?(v)}
  when Array then x.all?{|v|doc?(v)}
  when nil,true,false,String,Integer,Float then true
  else false
  end
end
levels=[nil,true,false,"x",42,1.5,{},[]]
2.times do
  old=levels.dup
  levels+=old.product(old)+old.map{|v|{"k"=>v}}
end
lengths=Hash.new(0)
levels.each do |value|
  result=Array(value)
  raise unless result.all?{|v|doc?(v)}
  raise if Array===value && !result.equal?(value)
  lengths[result.size]+=1
end
raise unless lengths.keys.sort==[0,1,2]
# Position 0 is stable under a write to position 1, but an alias can replace it.
source=["a",[]]
other=source
other[1]=false
raise unless String===source.first
other[0]=42
raise if String===source.first
raise unless doc?(source)
# Scalar conversion can change when a nonstandard object enters through a dirty write.
foreign=Object.new
def foreign.to_ary = [Object.new]
raise if doc?(Array(foreign))
p lengths
