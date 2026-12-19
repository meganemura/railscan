require_relative "mint_replay"
require "open3"
app,base,eff,out=ARGV
pin("tmp/r91/tx8/inventory.rb","8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc")
require File.expand_path("tmp/r91/tx8/inventory")
rows=JSON.parse(pin("#{base}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
raw,methods=JSON.parse(File.read("#{eff}/effective.json"))
raise unless raw==methods && raw.size==613
index=Hash.new{|h,k|h[k]=[]}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  src=File.read("#{app}/#{path}")
  Inventory.walk(Prism.parse(src).value) do |d,o,s|
    index[["::"+o,s.to_s,d.name.to_s]]<<[d,path]
  end
  [path,Digest::SHA256.hexdigest(src)]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
tails={}
expected={}
sites={}
[170,459,486,558,610,630,718,915,165,545].each do |id|
  row=rows.fetch(id-2)
  key=row["key"].take(3)
  raise id.to_s unless index[key].one?
  d,path=index[key].first
  raise if d.breadth_first_search{|n|%i[return_node break_node yield_node rescue_node ensure_node next_node retry_node redo_node].include?(n.type)}
  x=d.body.body.last
  tx=x.name==:transaction
  if tx
    raise if x.receiver || x.arguments || x.block.parameters
    x=x.block.body.body.last
    if Prism::IfNode===x
      raise if x.subsequent
      x=x.statements.body.last
    end
  end
  cmp=x.name==:==
  if cmp
    raise unless !x.safe_navigation? && !x.block && x.arguments.arguments.one? && Prism::IntegerNode===x.arguments.arguments.first
    x=x.receiver
  end
  raise if x.safe_navigation? || x.block
  sites[id]=[path,pins[path],x.location.start_offset,x.location.end_offset,x.name]
  expr=case x.name
  when :update_all,:delete_all
    raise unless x.receiver && x.arguments&.arguments.to_a.size==(x.name==:update_all ? 1 : 0)
    {count:{rule:x.name}}
  when :update_access,:revoke_families
    dep={165=>170,545=>718}.fetch(id)
    raise unless rows[dep-2]["key"][2]==x.name.to_s
    {forward:{child:tails.fetch(dep)}}
  else raise x.name.to_s
  end
  expr={compare:{child:expr}} if cmp
  tails[id]=tx ? {transaction:{child:expr}} : expr
  matches=methods.select{|m|JSON.parse(JSON.parse(m["key"]).first)==[row["path"],*key]}
  raise unless matches.one? && matches.first["branches"].one?
  expected[id]=RBS::Parser.parse_method_type(matches.first["branches"].first).type.return_type.to_s
  raise id.to_s unless expected[id]==row["type"]
end
active=%w[update_all delete_all transaction]
cuts=[[],*active.map{|s|[s]},active.take(2)]
cases=cuts.flat_map{|cut|tails.values.map{|e|[active-cut,e]}}
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate(cases))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"DmlTail.lean"),file)
puts log.lines.first
raise log unless status.success? && !log.include?("sorryAx")
loss=JSON.parse(log.lines.last).each_slice(tails.size).map do |vs|
  result=tails.keys.zip(vs).to_h
  raise unless result.compact.all?{|k,v|expected[k]==v}
  tails.keys-result.compact.keys
end
p loss
raise unless loss.map(&:size)==[0,7,3,2,10]
File.write("#{out}/ledger.json",JSON.pretty_generate({sites:sites,types:expected,cuts:cuts,loss:loss,
  requires:["hypothetical exact standard dispatch; no paired method evidence supplied",
            "synchronous row count, ordinary comparison and transaction, forward bridge, no early return"]}))
