require "json"
require "digest"
require "open3"
root,out=ARGV
def pinned(path,sha)
  raw=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
rows=pinned("#{root}/jsret1/decoded.json","abbde00ca8f4591ebbf29f29d168e3b43efc7c38ca3a363ee1663ca14bcf9033")
raise unless rows.map{|r|r["line"]}==(2..944).to_a
gaps={
  forwarded:[92,95,98,101,360,517,784,809,859].flat_map{|i|[i,i+1]},
  unused_keywords:[54,57,216,428,431],no_caller:[65,66,68,69,70,72,220],
  void:[248,293,332,445,582,652,836],existing:[357],raises:[422,493],
  opaque:[338],open_rest:[645]
}
raise unless gaps.values.flatten.sort==rows.select{|r|r["type"]=="untyped"}.map{|r|r["line"]}
stages=%w[books1 storage2 up1 ix3 he1 pe1 ti2 md1 sw1 rd1 vk1 bf1 ur1 fe2 rp1 kw1 ce1 mn1 bc1 tm1 ns2 ar1 as1 cbreg1 kws3 upin2 bear1 jsret1]
digest=Digest::SHA256.hexdigest(stages.map{|s|Digest::SHA256.file("#{root}/#{s}/ledger.json").hexdigest}.join)
raise unless digest=="f19fa739df160760b28c3fe13f7bad097a9d4fbbf6813366bf255cf08d7c8d67"
rules={}
seeds={}
history={}
stages.each_with_index do |stage,index|
  raw=File.binread("#{root}/#{stage}/ledger.json")
  doc=JSON.parse(raw)
  hash=Digest::SHA256.hexdigest(raw)
  doc.fetch("rules").each do |key,(type,*deps)|
    id=Integer(key)
    raise unless (2..944).cover?(id)
    if rules.key?(id)
      raise unless id==156 && stage=="tm1"
      history[id]=rules.fetch(id)
    end
    needs=deps.map do |dep|
      if dep>944
        premise=doc.fetch("premises").fetch(dep.to_s)
        ref=10000*(index+1)+dep
        raise unless (1001..1999).cover?(dep)
        seeds[ref]=[stage,hash,dep,premise]
        ref
      else
        raise unless dep>=2
        dep
      end
    end
    rules[id]={head:id,needs:needs,current:true,type:type,stage:stage,hash:hash}
  end
end
if ARGV[2]
  require_relative "prior_rules"
  prior_rules(root,ARGV[2],rows,rules,seeds)
end
if ARGV[4]
  require_relative "origin_index"
  OriginIndex.attach(ARGV[4],ARGV[3],root,rows,rules,seeds,out)
end
if ARGV[5]
  require_relative "accessor_origins"
  accessor_origins(root,ARGV[4],ARGV[5],rows,rules,seeds)
end
if ARGV[6]
  require_relative "guard_origins"
  guard_origins(root,ARGV[4],ARGV[5],rows,rules,seeds,ARGV[6])
end
if ARGV[7]=="base"
  require_relative "base_origins"
  base_origins(root,ARGV[4],ARGV[5],rows,rules,seeds,ARGV[6],out)
end
if ARGV[8]
  require_relative "remaining_origins"
  remaining_origins(root,ARGV[8],rows,rules,seeds)
end
if ARGV[9]=="more"
  require_relative "response_origins"
  response_origins(ARGV[4],ARGV[5],rows,rules,seeds,out)
end
rules.each do |id,r|
  raise id.to_s unless rows[id-2]["type"]==r[:type]
  r[:needs].each do |dep|
    next if seeds.key?(dep)||rules.key?(dep)
    row=rows.fetch(dep-2)
    raise if row["type"]=="untyped"
    seeds[dep]=["external",row["key"],row["type"]]
  end
end
def close(rules,roots)
  live=roots.dup
  loop do
    before=live.size
    rules.each{|i,r|live<<i if !live.include?(i) && (r[:needs]-live).empty?}
    return live if before==live.size
  end
end
obsolete=seeds.keys-rules.values.flat_map{|r|r[:needs]}
raise unless obsolete==history.fetch(156)[:needs].select{|dep|dep>944}
retired=seeds.slice(*obsolete)
seeds=seeds.except(*obsolete)
locate_roots(root,ARGV.fetch(3),seeds) if ARGV[2]
slots=rules.keys
# Group edited slots atomically without creating cycles in the slot proof graph.
groups=slots.group_by{|id|rows.fetch(id-2).fetch("key").take(3)}
groups.each_value do |ids|
  token=1000000+ids.min
  rules[token]={head:token,needs:ids,current:true,stage:"edited-group"}
end
all=seeds.keys
baseline=close(rules,all)
raise (rules.keys-baseline).inspect unless (rules.keys-baseline).empty?
cases=[[],*all.map{|i|[i]},all].map{|drop|{dropIds:drop,kept:close(rules,all-drop)}}
negative=cases[1...-1].map do |c|
  lost=slots-c[:kept]
  raise seeds[c[:dropIds].first].inspect if lost.empty?
  c.merge(kept:c[:kept]+[lost.first])
end
incomplete=cases.filter_map do |c|
  ids=groups.values.find{|xs|n=(xs-c[:kept]).size; n>0 && n<xs.size}
  c.merge(kept:c[:kept]+[1000000+ids.min]) if ids
end
negative.concat(incomplete)
Dir.mkdir(out) unless ARGV[4]
path="#{out}/cuts.json"
File.write(path,JSON.generate([all.map{|i|{head:i,needs:[],current:true}}+rules.values,cases+negative]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Withdraw.lean",path)
raise log unless ok.success? && !log.include?("sorryAx") &&
  JSON.parse(log.lines.last)==[true]*cases.size+[false]*negative.size
impact=cases.map{|c|[c[:dropIds],slots-c[:kept]]}
atomic=cases.map{|c|[c[:dropIds],groups.values.reject{|ids|c[:kept].include?(1000000+ids.min)}.flatten]}
File.write("#{out}/impact.json",JSON.pretty_generate({seeds:seeds,rules:rules,retired:retired,superseded:history,gaps:gaps,impact:impact,atomic:atomic}))
p [slots.size,groups.size,atomic.zip(impact).count{|a,b|a.last.size>b.last.size},all.size,cases.size,negative.size,impact[1...-1].max_by{|_,lost|lost.size},impact.last.last.size]

# Local counterfactual only. Earlier contributors are opaque here.
require "fileutils"
require "rbs"
drop=ARGV[2] ? rules.fetch(768).fetch(:needs) : [768]
drop=[710002] if ARGV[5]
remove=(atomic.to_h.fetch(drop)+drop.select{|i|i<=944}).sort
raise unless ARGV[5] || remove==(ARGV[2] ? [31,32,768,769,770,771] : [31,32,768,769,770])
before,copy=pinned("#{root}/jsret1/certificate.json","d588da1365d0dad32d82ed982f4f2e331fa4bb6abc378e425701bd090e667270")
if ARGV[5]
  raise unless remove==[700,701,719]
  before,copy=pinned("#{ARGV[5]}/certificate.json","8f7b948ab82edc66491892cbd0d2673407bfa572ed90c4c41bb1e7e0139e000b")
end
raise unless before==copy
old=pinned("#{root}/col1/certificate.json","402012d2d6810a91fe6ae1c23c1fc338735541ad439f1acc13aed670caaa2564").first
old=pinned("#{ARGV[2]}/run0/certificate.json","46e0f38b48481a0f2011a7229d42da7d06518240a980507d33196ddc40c1ea10").first if ARGV[2]
FileUtils.cp_r(File.join(ARGV[5] || "#{root}/jsret1","sig"),out)
remove.group_by{|id|rows[id-2]["key"].take(3)}.each do |key,ids|
  path=rows[ids.first-2].fetch("path")
  id=JSON.generate([path,*key])
  branch=before.find{|b|b["key"]==id}
  original=old.find{|b|b["key"]==id}
  raise unless branch["branches"].one? && original["branches"].one?
  current=branch["branches"].first
  replacement=ids==drop ? "() ?{ (?) -> untyped } -> untyped" : original["branches"].first
  file="#{out}/sig/#{path}"
  text=File.read(file)
  anchor="  def #{key.last}: "
  if ARGV[5]
    anchor="  private def #{key.last}: " if ids==[719]
    replacement=current.gsub("::String?","untyped")
  end
  src=anchor+current+"\n"
  raise unless text.lines.count(src)==1 && current!=replacement
  File.write(file,text.sub(src){anchor+replacement+"\n"})
  branch["branches"]=[replacement]
end
remove.each{|i|rows.fetch(i-2).merge!("type"=>"untyped","decoded"=>"untyped","status"=>"unknown")}
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
parsed={}
copy.each do |row|
  path,owner,kind,name=JSON.parse(row["key"])
  decls=parsed[path] ||= RBS::Parser.parse_signature(File.read("#{out}/sig/#{path}")).last
  defs=decls.select{|c|[owner,owner+"::_Record"].include?(c.name.to_s)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
  hits=defs.select{|m|m.name.to_s==name && m.kind==(kind=="true" ? :singleton : :instance)}
  raise row.inspect unless hits.one?
  row["branches"]=hits.first.overloads.map{|o|o.method_type.to_s}
  row["visibility"]=hits.first.visibility.to_s
end
raise unless before==copy
File.write("#{out}/certificate.json",JSON.generate([before,copy]))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:remove.to_h{|i|[i,["untyped"]]},drop:drop,
  scope:"local counterfactual, earlier dependency edges outside graph; effective.rb and slot_audit.rb required"}))
