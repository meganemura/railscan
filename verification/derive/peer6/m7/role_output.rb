require_relative "forward_catalog"
base,out=ARGV
rows=JSON.parse(pin("#{base}/roles.json","27a7c3210dbb798d2a16ac37bca16eba498e06d5f1d08159a78f9ee6b2451088")).fetch("rows")
def tokens(t)
  case t
  when RBS::Types::Optional then tokens(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|x|tokens(x)}
  when RBS::Types::ClassInstance
    raise unless t.args.empty?
    t.name.to_s.delete_prefix("::").then{|name|[name]}
  when RBS::Types::ClassSingleton then ["@"+t.name.to_s.delete_prefix("::")]
  else raise t.to_s
  end
end
b,n=builder(base)
checks=rows.group_by{|r|r["owner"]}.map do |owner,group|
  ts=group.first.fetch("types")
  ms=b.build_instance(n.fetch(owner)).methods
  fn=lambda do |name|
    row=group.find{|r|r["name"]==name}
    m=ms.fetch(name.to_sym)
    raise unless bound(m,row["origin"]) && m.method_types.one?
    m.method_types.first.type
  end
  read=->(name){tokens(fn.call(name).return_type)}
  setter=fn.call("leafable=")
  raise unless setter.required_positionals.one?
  [ts,{instances:read.call("leafable"),classes:read.call("leafable_class"),
    build:read.call("build_leafable"),writerInput:tokens(setter.required_positionals.first.type),
    writerReturn:read.call("leafable="),reload:read.call("reload_leafable"),name:read.call("leafable_name"),
    singles:ts.map{|t|read.call(t.downcase)},ids:ts.map{|t|read.call(t.downcase+"_id")}}]
end
raise unless checks.size==2
mutants=checks.flat_map do |ts,l|
  [l.merge(instances:ts),l.merge(classes:ts),l.merge(build:ts+["nil"]),
   l.merge(writerInput:ts+["Other","nil"]),l.merge(writerReturn:["nil"]),l.merge(reload:ts),
   l.merge(name:["Symbol"]),l.merge(singles:l[:singles].reverse),l.merge(ids:[["Integer"]]*3)].map{|r|[ts,r]}
end
Dir.mkdir(out)
File.write("#{out}/checks.json",JSON.generate(checks+mutants))
FileUtils.cp("#{__dir__}/RoleState.lean",out)
Dir.chdir(out) do
  abort unless system("lean","-o","RoleState.olean","RoleState.lean")
  log,ok=Open3.capture2e({"LEAN_PATH"=>Dir.pwd},"lean","--run","#{__dir__}/RoleOutput.lean","checks.json")
  raise log unless ok.success? && !log.include?("sorryAx")
  results=JSON.parse(log.lines.last)
  raise unless results==[true]*2+[false]*18
  p results.tally
end
