require_relative "origin_index"
require "rbs"
require "open3"
app,root,out,projection=ARGV
projection||="unit1"
def pin(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
rows=pin("#{root}/#{projection}/decoded.json","73e6035dd3171c994ab68e9e1825c3a375413b5597fd0451822165b2c6bd47fe")
rules,cases=pin("#{root}/hold2/cases.json","33052659050845290b5ddc14e63951d9da0df675489321afa43d362f9991f5e7")
rules.reject!{|r|cases.first["dropIds"].include?(r["head"])}
consts={}
sources={"const1"=>"8ed60d15a3fc81bb687fe8acba0fc908d2934b3d79d51b5b4d58dcacd9b97630",
 "unit1"=>"b35e759a8207199e90322247329886000c6cf7e76ff78e6be1b5d60338f87827"}
sources["arrays1"]="3100ffac3f80341ba8417dd91b47c605d84c5058c212128be202d2b2c312f619" if %w[arrays1 mixed1 pattern0 fetch0].include?(projection)
sources["mixed1"]="52226a815a67cc8961fc5fed9ba1a2b6bdc4191bd98452de817816da7a6868ec" if %w[mixed1 pattern0 fetch0].include?(projection)
sources["pattern0"]="4164778b463975114e48be0e6eaf974880bf9b57d66196c42eaf24dd9fbac3e3" if %w[pattern0 fetch0].include?(projection)
if projection=="fetch0"
  sources["atomic0"]="8edfb2764ff02c17fdbfb2fafb0e5cf89d570a5048a7d1847d8c364ec0b745ac"
  sources["fetch0"]="0eb65611b6f7b3941afcf5d1f83a342bf83a2de262cb9fe59f5134f22b3de7b6"
end
sources.each do |stage,sha|
  pin("#{root}/#{stage}/ledger.json",sha)["constants"].each do |f,(key,ty)|
    owner,name=JSON.parse(key)
    ds=RBS::Parser.parse_signature(File.read("#{root}/#{projection}/sig/#{f["target"]}")).last
    hits=ds.select{|d|d.name.to_s==owner}.flat_map(&:members).grep(RBS::AST::Declarations::Constant).select{|c|c.name.to_s==name}
    raise key unless f["key"]==key && hits.one? && hits.first.type.to_s==ty && !consts.key?(key)
    consts[key]=[830000+consts.size,ty,f]
  end
end
refs=[]
groups=rows.group_by{|r|r["key"].first(3)}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  src=File.read("#{app}/#{path}")
  tree=Prism.parse(src)
  raise path unless tree.success?
  OriginIndex.index(tree.value).each do |span,(*key,d)|
    next unless slots=groups[key]
    todo=[d.body,d.parameters].compact
    until todo.empty?
      n=todo.pop
      next if Prism::DefNode===n
      todo.concat(n.compact_child_nodes)
      next unless Prism::ConstantReadNode===n || Prism::ConstantPathNode===n
      # Conditional lexical resolution only. No inference from a suffix match.
      owner=key.first.delete_suffix("::ClassMethods")
      target=Prism::ConstantReadNode===n ? [owner,n.name.to_s] : ("::"+n.slice.delete_prefix("::")).rpartition("::").values_at(0,2)
      next unless fact=consts[JSON.generate(target)]
      refs<<[fact.first,slots.map{|r|r["line"]},path,span,n.location.start_offset,n.slice]
    end
  end
  [path,Digest::SHA256.hexdigest(src)]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
def close(rs)
  seen={}
  loop do
    n=seen.size
    rs.each{|r|seen[r["head"]]=true if r["current"] && r["needs"].all?{|i|seen[i]}}
    return seen.keys if seen.size==n
  end
end
before=close(rules)
ids=consts.values.map(&:first)
raise unless (rules.map{|r|r["head"]}&ids).empty?
rules.concat(consts.values.map do |i,_,fact|
  deps=fact.fetch("available",[]).map{|k|consts.fetch(k).first}
  {"head"=>i,"current"=>true,"needs"=>deps}
end)
refs.each do |id,slots,*|
  rules.each{|r|r["needs"]|=[id] if slots.include?(r["head"])}
end
cs=[[],*ids.map{|i|[i]},ids].map{|drop|{dropIds:drop,kept:close(rules.reject{|r|drop.include?(r["head"])})}}
raise unless cs.first[:kept]-ids==before || (cs.first[:kept]-ids).sort==before.sort
loss=cs.map{|c|(before-c[:kept]).select{|i|i.between?(2,944)}}
bad=cs.zip(loss).filter_map{|c,l|c.merge(kept:c[:kept]+[l.first]) unless l.empty?}
if %w[mixed1 pattern0 fetch0].include?(projection)
  parent,child=%w[DEVICE_CODE_GRANT_TYPE GRANT_TYPES].map{|name|consts.fetch(JSON.generate(["::Oauth",name])).first}
  c=cs.find{|row|row[:dropIds]==[parent]}
  raise if c[:kept].include?(child)
  bad<<c.merge(kept:c[:kept]+[child])
end
if projection=="fetch0"
  parent,child=[["::Oauth::TokenGenerator","PREFIXES"],["::ApiToken","PREFIX"]].map{|key|consts.fetch(JSON.generate(key)).first}
  c=cs.find{|row|row[:dropIds]==[parent]}
  raise unless before.include?(child)==false && cs.first[:kept].include?(child) && !c[:kept].include?(child)
  bad<<c.merge(kept:c[:kept]+[child])
end
Dir.mkdir(out)
file="#{out}/cuts.json"
File.write(file,JSON.generate([rules,cs+bad]))
File.write("#{out}/reads.json",JSON.pretty_generate({constants:consts,refs:refs,loss:loss,requires:["stable lexical and qualified lookup","conservative whole method hold, no claim of necessity or complete dependency discovery"]}))
p [refs.size,refs.map(&:first).uniq.size,refs.map{|r|r[1]}.uniq.size,loss.last.size,bad.size]
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Withdraw.lean"),file)
raise log[0,500] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*cs.size+[false]*bad.size
