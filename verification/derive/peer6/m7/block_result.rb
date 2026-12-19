require_relative "forward_catalog"
require "prism"
facts,packets,links,base,core,out=ARGV
ts=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
cases=JSON.parse(pin(packets,"489121448c1f219016200a156164c5cbcfe7492d73bb1eaba72fb817944b772d")).last(26)
rows=JSON.parse(pin(links,"2da297d162d4cd79b76d50da61780cda58c76fbbeee8e761f1c8301b36524068"))
pin("#{base}/certificate.json","af64b9b6989591357a2cc1f49f3047266be4bec0ed4069e73f2a8c64d61ddd34")
sites=cases.to_h{|p|[p.fetch("caller").values_at("path","offset","method"),p]}
raise unless sites.size==26
tails=[]
ts.each do |t|
  next unless code=t["code"]
  tree=Prism.parse("def render_template\n"+code+"\nend")
  raise unless tree.success?
  nodes=[tree.value]
  key=->(n){[t["path"],n.location.start_offset,n.name.to_s]}
  nodes.each do |n|
    nodes.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && (p=sites[key.call(n)])
    all=[n.block.body]
    all.each{|x|all.concat(x.compact_child_nodes)}
    plain=all.none?{|x|x.type.to_s.match?(/next|break|redo|rescue|return|retry|ensure/)}
    last=n.block.body.body.last
    raise last.slice unless last.receiver.slice=="@output_buffer" && !last.safe_navigation? &&
      last.arguments.arguments.one? && %i[safe_append= append=].include?(last.name)
    rhs=last.arguments.arguments.first
    raise rhs.slice unless Prism::CallNode===rhs
    literal=rhs.name==:freeze && Prism::StringNode===rhs.receiver && !rhs.arguments && !rhs.block
    child=literal ? nil : sites.fetch(key.call(rhs))
    tails << {copies:[],site:p,plain:plain,setter:last.attribute_write?,literal:literal,child:child}
  end
end
raise unless tails.size==26 && tails.map{|x|x[:site]}.uniq.size==26
by=tails.group_by{|x|x[:site]["name"]}
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
expected,decoded=JSON.load_file("#{base}/certificate.json")
changed=0
rows.each do |key,row|
  next unless by.key?(key.last)
  file="#{out}/sig/#{key.first}"
  old=row.fetch("newLine")
  line=old.sub(" -> untyped }"," -> ::String }")
  text=File.read(file)
  raise old unless old!=line && text.scan(old).one? && text.sub!(old,line)
  File.write(file,text)
  members=RBS::Parser.parse_signature(text).last.select{|d|d.name.to_s==key[1]}.flat_map(&:members)
  hit=members.select{|m|m.location.source==line}
  raise unless hit.one?
  block=hit.first.overloads.fetch(0).method_type.block
  result=block.type.return_type.to_s
  raise unless result=="::String"
  by.fetch(key.last).each{|x|x[:copies]<<{key:key,source:row,line:hit.first.location.source}}
  changed+=1
  i=expected.index{|e|JSON.parse(e["key"])==key}
  next unless i
  by.fetch(key.last).each{|x|x[:decoded]=result}
  expected[i]["branches"].each{|s|raise unless s.sub!(" -> untyped }"," -> ::String }")}
  decoded[i]["branches"]=branches(hit.first)
end
raise unless expected==decoded && changed==153 && by.size==10
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
bad=tails.flat_map{|x|[[x.merge(plain:false)],[x.merge(setter:false)],[x.merge(decoded:"Integer")]]}
child=tails.select{|x|x[:child]}
raise unless child.one?
x=child.first
bad << [x.merge(child:x[:child].merge("lookup"=>{"expected"=>"", "contexts"=>[]}))]
bad << []
bad+=tails.map{|t|[t.merge(copies:[])]}
bad+=by.values.map{|group|t=group.first;[t.merge(copies:t[:copies].drop(1)+[t[:copies].first.merge(line:"other")])]}
groups=by.values+bad
path="#{out}/tails.json"
File.write(path,JSON.generate(groups))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/BlockResult.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*by.size+[false]*bad.size
p [tails.size,changed,by.size,bad.size]
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
