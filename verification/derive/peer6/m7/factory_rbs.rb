require_relative "forward_catalog"
require "prism"
app,root,inventory,life,out=ARGV
path="app/models/oauth/error.rb"
sha="3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072"
tree=Prism.parse(pin("#{app}/#{path}",sha))
raise unless tree.success?
other=JSON.parse(pin(inventory,"b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1")).last
owner="::Oauth::Error"
b,map=builder(root)
instance=b.build_instance(map.fetch(owner))
single=b.build_singleton(map.fetch(owner))
type=lambda do |d,key,visibility=:public|
  m=d.methods.fetch(key)
  raise key.inspect unless m.defined_in.to_s==owner && m.accessibility==visibility && m.method_types.one?
  m.method_types.first.to_s
end
klass=tree.value.statements.body.first
raise unless klass.constant_path.slice=="Oauth::Error"
scope=klass.body.body.grep(Prism::SingletonClassNode)
raise unless scope.one? && Prism::SelfNode===scope.first.expression
rows=scope.first.body.body.grep(Prism::DefNode).map do |fn|
  raise unless fn.parameters.slice=="description = nil" && fn.body.body.one?
  call=fn.body.body.first
  raise unless call.name==:new && !call.receiver && !call.block && call.arguments.arguments.size==2
  code,alt=call.arguments.arguments
  raise unless Prism::SymbolNode===code && Prism::OrNode===alt &&
    Prism::LocalVariableReadNode===alt.left && alt.left.name==:description &&
    Prism::StringNode===alt.right
  loc=call.location
  id=[path,loc.start_offset,"new"]
  {id:id,owner:owner,name:fn.name,code:code.value,msg:alt.right.unescaped,
   site:[sha,loc.start_offset,loc.end_offset,"new",0].join(":"),
   factory:type.call(single,fn.name),ctor:type.call(single,:new),
   initializer:type.call(instance,:initialize,:private),serial:type.call(instance,:as_json)}
end
raise unless rows.size==13 && rows.map{|x|x[:id]}.sort==other.select{|a|a.first==path}.sort
bad=rows.flat_map{|r|[r.merge(code:"other"),r.merge(ctor:r[:initializer]),r.merge(serial:r[:serial].delete("?"))]}
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(life)},"lean","--run","#{__dir__}/FactoryRbs.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*13+[false]*39
p [rows.size,bad.size]
