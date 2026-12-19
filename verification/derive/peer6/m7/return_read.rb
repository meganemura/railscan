require_relative "forward_catalog"
source,out = ARGV
bytes = pin(source,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685")
f = JSON.parse(bytes)
base = f["rows"].map{|r|r["proj"]["baseline"]}
novel = f["decoded"]-base
raise unless novel.size==483 && novel.uniq.size==483
Dir.mkdir(out)
def passes?(name,file)
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/#{name}.lean",file)
  raise log[0,400] unless ok.success?
  JSON.parse(log.lines.last)
end
raise unless passes?("ReturnRead",source)
i = f["rows"].index{|r|r["proj"]["query"] && r["tags"]==%w[text safe nil]}
raise unless i
row = f["rows"][i]
stale = row["proj"]["candidate"]["branches"].first
narrow = stale.delete_suffix("?")
raise unless RBS::Parser.parse_method_type(narrow).type.return_type.to_s=="::String"
[row["proj"]["candidate"],f["decoded"][i]].each{|e|e["branches"]=[narrow]}
file = "#{out}/stale.json"
File.write(file,JSON.generate(f))
raise unless passes?("BoundRead",file) && !passes?("ReturnRead",file)
row["tags"].delete("nil")
file = "#{out}/narrow.json"
File.write(file,JSON.generate(f))
raise if passes?("ReturnRead",file)
puts [novel.size,i,stale,narrow].inspect
