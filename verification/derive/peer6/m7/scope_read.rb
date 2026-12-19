require_relative "forward_catalog"
input,boot,steps,plan,out = ARGV
f = JSON.parse(pin(input,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685"))
views = JSON.parse(pin(boot,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["views"]
requests = JSON.parse(pin(steps,"8b0780a8fa8b97d6b3cb0b090d0a89f7fa1b92f07b847799200b3440965594a7"))["result"]
ids = JSON.parse(pin(plan,"a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1"))["hosts"]
raise unless views.size==37 && ids.size==30 && (ids-views.map{|v|v["owner"]}).empty?
ids += views.map{|v|v["owner"]}-ids
hosts = views.map{|v|{id:ids.index(v["owner"]),helpers:v.fetch("helpers")}}
needs = requests.filter_map do |r|
  next unless r["group"]=="one_visible"
  iface,name = r["key"]
  provider,definition = r["provider"].split("#")
  raise unless name==definition
  {key:JSON.generate([iface,name,iface]),receiver:iface.delete_prefix("::").delete_suffix("::_View"),
   provider:provider.delete_prefix("::"),name:}
end
raise unless needs.size==483 && needs.map{|d|d[:key]}.uniq.size==483
Dir.mkdir(out)
def check(input,inventory,expected)
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/ScopeRead.lean",input,inventory)
  raise log[0,300] unless ok.success? && JSON.parse(log.lines.last)==expected
  p [File.basename(input),File.basename(inventory),expected]
end
file = "#{out}/scope.json"
File.write(file,JSON.generate({hosts:,needs:}))
check(input,file,true)
q = f["rows"].filter_map{|r|r["proj"]["query"]}.find{|v|v["hosts"].size==30}
q["hosts"].pop
q["refs"].pop
bad = "#{out}/short.json"
File.write(bad,JSON.generate(f))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/ReturnRead.lean",bad)
raise unless ok.success? && JSON.parse(log.lines.last)
check(bad,file,false)
extra = "#{out}/new.json"
hosts.find{|h|h[:id]==30}[:helpers] |= [needs.first[:receiver]]
File.write(extra,JSON.generate({hosts:,needs:}))
check(input,extra,false)
