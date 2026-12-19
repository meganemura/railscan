require_relative "accessor_flow"

def infer(src)
  tree=Prism.parse(src)
  raise unless tree.success?
  writes,barriers=2.times.map { Hash.new { |h,k| h[k]=[] } }
  AccessorFlow.scan(tree,"sample.rb",["flag"],[],{},writes,barriers)
  AccessorFlow.derive(writes["flag"],barriers["flag"])
end
base="obj.flag = true; other.flag = false;"
raise unless infer(base)==["bool?","bool"]
raise if infer("obj.flag")
[
  "obj.instance_variable_set(:@flag, 3)", "obj.instance_variable_set(key, 3)",
  "obj.flag = unknown", "x.flag = 1", "x.flag ||= 1", "x.flag += 1",
  "x.flag, y = 1,2", "@flag = 3", "@flag, b = 3,4", "x.assign_attributes(flag: 1)",
  "x.send(:flag=, 4)", 'x.public_send("flag=", 4)'
].each { |expr| raise expr if infer(base+expr) }
raise unless infer(base+"obj.other = 7")==["bool?","bool"]
# Generated methods are not sealed. A variable-name based write bypasses the setter.
obj=Class.new { attr_accessor :flag }.new
raise unless obj.flag.nil?
obj.flag=true
obj.instance_variable_set(:"@#{:flag}",7)
raise unless obj.flag==7
puts "14 assertions plus independent write and dynamic bypass"
