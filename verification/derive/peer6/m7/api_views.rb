require_relative "forward_catalog"
facts,ledger,root,input,out,history,app=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
api=JSON.parse(pin(ledger,"23ec65087daa92bb35bff50f9250eb3b5d0fb0ae0e2839376639c334cea4f616"))
inner=JSON.parse(pin(input,"19e5fe5872dcf8288fe4c9e09ccefd6ca5e759136b7c7a6416fe3c5830ee9cf6"))
groups=JSON.parse(pin("#{root}/refs.json",history ? "ef453880634ed48c2414ba8ee2756b025f725c3dd542daf0c09840ab53e4fd7c" : "7aa4c94b419cfbc91851a053b2997cd0e42275fa46aeb6020dcd13adde87b291"))
groups=groups.select{|r|r["name"]==(history ? "cookies" : "signed_in?")}
ns=fs.fetch("namespaces").to_h{|r|["::"+r.fetch("name"),r]}
hosts=inner.select{|c|c["name"]=="signed_in?"}
file="sig/_views.rbs"
lines=pin("#{root}/#{file}",history ? "e021d6d3582604e3395d4b3defb623e91e766118c4ab90e9592b6627c0b7a130" : "73b018c5021fc4ccb9c150c1cd9fe2435b72dc99061cb22cd794c0e7fab3c791").lines
cat=catalog(root)
interfaces={}
Dir.glob("#{root}/sig/**/*.rbs").each do |path|
  RBS::Parser.parse_signature(File.read(path)).last.grep(RBS::AST::Declarations::Interface).each do |d|
    next unless d.name.to_s.end_with?("::_View")
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      k=[d.name.to_s,m.name.to_s]
      raise if interfaces.key?(k)
      interfaces[k]=branches(m)
    end
  end
end
if history
  manifest=JSON.parse(pin(history,"73ca71f15cd20afa37b310624887fd08cc3309c7d2cef9d96d1ed4d2f0d52ada"))
  actual=Dir.chdir(app){Dir.glob("{app,config,lib}/**/*.rb").sort.to_h{|f|[f,Digest::SHA256.file(f).hexdigest]}}
  raise unless actual==manifest.fetch("inputs")
  log,status=Open3.capture2e("lean","#{__dir__}/RequestHistory.lean")
  raise log unless status.success?
end
cert=[]
refs=[]
api.select{|x|x["key"].to_s.start_with?("::controller:") && (!!history == %w[alert notice].include?(x["method"]))}.group_by{|x|x["method"]}.each do |name,rows|
  sig=rows.map{|x|x.fetch("provider")}.uniq
  raise name unless sig.one? && rows.size==15 && rows.map{|x|x.fetch("key")}.uniq.one?
  result=sig.first.split(" -> ").last
  raise if result=="untyped"
  raise if history && result!={"alert"=>"::String?","notice"=>"nil"}.fetch(name)
  rows.each do |x|
    raise name unless x["changed"] && interfaces.fetch([x["iface"],name])==sig
  end
  hosts.each do |h|
    k=h["host"]
    v=fs.fetch("views").find{|x|x["owner"]=="::"+k}
    raise unless v.fetch("helper_methods").any?{|m|m["name"]==name && !m["singleton"] && m["visibility"]=="public"}
    deps=rows.select{|x|x["parents"].include?("::"+k)}
    raise if deps.empty?
    path=h.fetch("path").map do |e|
      n=ns.fetch(e["key"])
      raise name if n.fetch("defined_methods").any?{|m|m["name"]==name && !m["singleton"]}
      {key:e["key"],hit:false}
    end
    owner=deps.first["key"]
    cert << {host:k,wrapper:"helper_method",name:,path:path+[{key:owner,hit:true}],owner:,inner:result,outer:result,deps:}
  end
  groups.each do |r|
    _,m=cat.fetch(r["view"]+"#"+name)
    idx=m.location.start_line-1
    raise name unless lines[idx]=="  def #{name}: #{rows.first.fetch("original")}\n"
    lines[idx]="  def #{name}: #{sig.first}\n"
    refs << r.merge("name"=>name,"result"=>result)
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
File.write("#{out}/#{file}",lines.join)
b,keys=builder(out)
refs.each do |r|
  m=b.build_instance(keys.fetch(r["view"])).methods.fetch(r["name"].to_sym)
  raise unless m.defined_in.to_s==r["view"] && m.accessibility==:public &&
    m.method_types.map(&:to_s)==["(*untyped, **untyped) ?{ (?) -> untyped } -> "+r["result"]]
end
File.write("#{out}/history.json",JSON.generate(manifest)) if history
File.write("#{out}/api.json",JSON.generate(cert))
File.write("#{out}/refs.json",JSON.generate(refs))
p [cert.size,refs.size,refs.sum{|r|r["hosts"].size},lines.grep(/ -> untyped$/).size]
