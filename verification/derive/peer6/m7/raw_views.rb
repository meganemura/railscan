require_relative "forward_catalog"
root,joined,out=ARGV
f=JSON.parse(pin(joined,"6d15f222583ede79e85f31f41bfaee1316963d0c9ff9c1f6f7ee26f483578f6c"))
b,_=builder(root)
views=b.env.interface_decls.keys.select{|k|k.to_s.end_with?("::_View")}
files=Dir.glob("sig/**/*.rbs",base:root).sort
index=files.select{|path|File.read("#{root}/#{path}").match?(/^interface .*::_View$/)}
raise unless index.size==views.size && views.size==16
methods={}
views.each do |owner|
  b.build_interface(owner).methods.each do |name,m|
    key=[owner.to_s,name.to_s,owner.to_s]
    raise unless m.defined_in==owner && m.method_types.one? && m.accessibility==:public
    t=m.method_types.first
    methods[key]=[t.to_s,t.type.return_type.to_s]
  end
end
order=f["decoded"].map{|row|JSON.parse(row["key"])}
raise unless methods.size==1501 && methods.keys.sort==order.sort
File.write(out,JSON.generate([index,order.map{|key|methods.fetch(key)}]))
p [views.size,methods.size]
File.write(out+".named",JSON.generate(methods.map{|key,(sig,_)|[JSON.generate(key),sig]}.sort))
