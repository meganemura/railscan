require_relative "forward_catalog"
base,classes,leaf,expr,core,out=ARGV
all,other=JSON.parse(pin("#{base}/inventory.json","b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1"))
prior=JSON.parse(pin(classes,"e1f3662e4b4d9e83918e23f8400bb9c7a3282f1a77d51f017f7814b909ca56b8")).first
keywords=JSON.parse(pin("#{base}/tests.json","4b7dfbad1d404d5a810bc6f79a5e27e8ea8842b1a4621a75158f917da2c9c8ed")).last(33)
flags=JSON.parse(pin("#{base}/accepted.json","f290058fdb8c3e28a25cbe3ae74e6497dc22c8ad95714dc828b87e3d8c1a3ed3")).last
controllers=JSON.parse(pin(leaf,"09013f00536cfceb2cea3861ac421777cada936f2a50e2a84fa4dcb65fe22dc4")).take(3)
bundle=JSON.parse(pin("#{expr}/cases.json","c3bac7346328104753baa5868d2db0586f2dac3acdf08a1185c3a352d262c43f")).first
# Only Account changes between the two trees. No previously accepted
# keyword was removed from its create! overload.
old=Dir.glob("#{base}/sig/**/*.rbs").sort.map{|p|p.delete_prefix(base+"/")}
raise unless old==Dir.glob("#{expr}/sig/**/*.rbs").sort.map{|p|p.delete_prefix(expr+"/")}
diff=old.reject{|p|FileUtils.compare_file("#{base}/#{p}","#{expr}/#{p}")}
raise unless diff==["sig/account.rbs"]
before=File.binread("#{base}/sig/account.rbs")
after=File.binread("#{expr}/sig/account.rbs")
raise unless after.sub("?embed_providers: "+bundle["recordType"],"?embed_providers: untyped")==before
index={}
add=lambda do |id,kind,item,deps|
  key=JSON.generate(id)
  raise key if index.key?(key)
  index[key]={key:key,dependencies:[id.first,"owner:"+id.last,"dispatch","source","effective_rbs",*deps].uniq,
    evidence:{kind=>{item:item}}}
end
prior["calls"].zip(prior["inventory"]).each do |c,i|
  raise unless c["id"]==i["id"]
  deps=[i["route"]]
  deps<<"virtual" if i["args"].any?{|k,_|k=="password"} || %w[direct firstRun].include?(i["route"])
  deps<<"permit" if c["param"]
  deps.concat(%w[upload checkbox theme]) if i["route"]=="book"
  add.call(JSON.parse(i["id"]),:earlier,c,deps)
end
keywords.zip(flags).each do |r,ok|
  next unless ok
  add.call(r["id"],:simple,r,r["id"].last=="Page" ? ["body_writer"] : ["keyword"])
end
controllers.each do |r|
  deps={"Page"=>["body_writer"],"Picture"=>["upload"],"Section"=>["default"]}
  add.call(r["id"],:controller,r,["permit",*deps.fetch(r["id"].last)])
end
expressions={
  ["app/models/demo_content.rb",39,"new","Section"]=>%w[documents],
  ["app/models/demo_content.rb",35,"new","Page"]=>%w[documents body_writer],
  ["app/models/first_run.rb",10,"create!","Account"]=>%w[constant],
  ["test/controllers/pages_controller_test.rb",103,"new","Page"]=>%w[caller body_writer]}
expressions.each do |id,deps|
  kind=deps.first
  docs=kind=="documents" ? bundle["docs"].select{|d|d["sectionCase"]==(id.last=="Section")} : []
  row=bundle.merge("docs"=>docs,"records"=>kind=="constant" ? bundle["records"] : [],
    "callers"=>kind=="caller" ? bundle["callers"] : [])
  add.call(id,kind.to_sym,row,deps)
end
ids=all.map{|key,_|JSON.generate(key)}
raise unless ids.size==56 && index.keys.sort==ids.sort && other.size==84
rows=ids.map{|k|index.fetch(k)}
batch={ids:ids,rows:rows}
bad=[batch.merge(rows:rows.drop(1)),batch.merge(rows:rows.reverse),batch.merge(rows:rows*2,ids:ids*2)]
Dir.mkdir(out)
path="#{out}/joined.json"
File.write(path,JSON.generate([batch]+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/ConstructorInventory.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true,false,false,false]
cuts=rows.flat_map{|r|r[:dependencies]}.uniq.to_h{|d|[d,rows.filter_map{|r|r[:key] if r[:dependencies].include?(d)}]}
raise unless JSON.parse(log.lines[-2]).to_h==cuts
File.write("#{out}/cuts.json",JSON.generate(cuts))
p cuts.slice(*%w[virtual permit upload body_writer documents dispatch]).transform_values(&:size)
