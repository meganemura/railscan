require_relative "forward_catalog"
app,base,eff,out=ARGV
pin("tmp/r91/tx8/inventory.rb","8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc")
require File.expand_path("tmp/r91/tx8/inventory")
records=JSON.parse(pin("#{base}/ledger.json","5fe4dc26d88ed21677d11e8d2b8a13ead1f91a5c32651780304178a8b5bb4972"))["records"]
cases=JSON.parse(pin("#{base}/status.json","3a50369ac0d43a0c2b17d30f3c1a500b677b8e1b03fff541fcef1e9c514d6e73"))
certs=records.keys.zip(cases.take(records.size)).to_h
raw,methods=JSON.parse(File.read("#{eff}/effective.json"))
raise unless raw==methods && methods.size==613
rows=JSON.parse(pin("#{base}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
owners={8=>"Account",263=>"Page",278=>"Page",375=>"Leaf",378=>"Leaf",532=>"Oauth::Client",551=>"Oauth::Client",866=>"Session",909=>"User",916=>"User"}
index=Hash.new{|h,k|h[k]=[]}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  src=File.read("#{app}/#{path}")
  Inventory.walk(Prism.parse(src).value){|d,o,s|index[["::"+o,s.to_s,d.name.to_s]]<<[path,d]}
  [path,Digest::SHA256.hexdigest(src)]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
sites={}
bad=[]
good=owners.map do |id,model|
  r=rows.fetch(id-2)
  key=r.fetch("key").take(3)
  raise unless index[key].one?
  path,d=index[key].first
  raise if d.breadth_first_search{|x|%i[return_node break_node retry_node redo_node rescue_node ensure_node].include?(x.type)}
  tail=d.body.body.last
  ctx="direct"
  if Prism::IfNode===tail && !tail.subsequent
    ctx="guarded"
    tail=tail.statements.body.last
  elsif Prism::CallNode===tail && !tail.receiver && tail.name==:transaction && tail.block
    ctx="transaction"
    tail=tail.block.body.body.last
  end
  raise unless Prism::CallNode===tail && !tail.safe_navigation? && !tail.block
  target="::#{model}##{tail.name}"
  c=certs.fetch(target)
  raise unless c["rule"]==records[target]["rule"]
  sites[id]=[path,pins[path],tail.location.start_offset,tail.location.end_offset,target,ctx]
  hits=methods.select{|m|JSON.parse(JSON.parse(m["key"]).first)==[r["path"],*key]}
  raise unless hits.one? && hits.first["branches"].one?
  result=RBS::Parser.parse_method_type(hits.first["branches"].first).type.return_type
  ty=result.to_s
  ty="true?" if RBS::Types::Union===result && result.types.map(&:to_s).sort==%w[nil true]
  pair={source:c,ctx:ctx,result:ty}
  bad<<pair.merge(result:"true")<<pair.merge(source:c.merge("active"=>[]))
  pair
end
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"StatusCaller.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*10+[false]*20
File.write("#{out}/sites.json",JSON.pretty_generate(sites))
p sites.values.map(&:last).tally
