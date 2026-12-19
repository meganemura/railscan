require "json"
require "digest"
require "open3"
require "prism"
app,root,out=ARGV
def read_pin(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
hold,sha=ARGV[3]=="exact" ? ["hold2","33052659050845290b5ddc14e63951d9da0df675489321afa43d362f9991f5e7"] : ["hold1","42abf27af1459dc02d439ce30908824a457235a8c4b3a4f3b5444f24dff5735e"]
rules,cases=read_pin("#{root}/#{hold}/cases.json",sha)
rows=read_pin("#{root}/virt2/decoded.json","73e6035dd3171c994ab68e9e1825c3a375413b5597fd0451822165b2c6bd47fe")
factory=read_pin("#{root}/factory/ledger.json","ee369ca71024775a8e4d942f5851654a852b537751b4fade819fae92d0dd4f7e")
entry=read_pin("#{root}/entry1/stores.json","eb0618eafc60671bd23aa61d2811f0cf4e3796d1d8d8908aaf96b904895df9fe")["rules"].fetch("651")
ids=(653..677).step(2).to_a
raise unless ids==factory["sites"].keys.map(&:to_i).sort
calls=[]
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  src=File.read("#{app}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  ast=Prism.parse(src)
  raise unless ast.success?
  todo=[ast.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && n.receiver&.slice=="Oauth::Error"
    id=ids.find{|i|rows[i-2]["key"][2]==n.name.to_s}
    raise unless id && !n.block && (n.arguments&.arguments||[]).size<=1
    kind=case a=n.arguments&.arguments&.first
    when nil then "default"
    when Prism::StringNode,Prism::InterpolatedStringNode then "text"
    else
      raise unless a.slice=="invalid.record.errors.full_messages.to_sentence"
      "sentence"
    end
    calls<<[id,kind,path,sha,n.location.start_line,n.slice]
  end
  [path,sha]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
raise unless calls==factory["calls"] && calls.size==46
rules.reject!{|r|cases.first.fetch("dropIds").include?(r["head"])}
premises={820000=>"closed supplied input sources, correct constants and ordinary binding",
  820001=>"typed interpolation and string literals",820002=>"standard full_messages.to_sentence returns String",
  820003=>"factory argument lowering, forwarding into initialize, no other supplied inputs"}
def add(rs,id,deps)
  raise id.to_s if rs.any?{|r|r["head"]==id}
  rs<<{"head"=>id,"needs"=>deps,"current"=>true}
end
calls.each_with_index{|c,i|premises[821000+i]=c}
premises.each_key{|id|add(rules,id,[])}
ids.each do |id|
  raise unless rows[id-2]["type"]=="::String?"
  sites=calls.each_index.select{|i|calls[i].first==id}
  raise if sites.empty?
  deps=sites.flat_map{|i|[821000+i,{"default"=>nil,"text"=>820001,"sentence"=>820002}.fetch(calls[i][1])].compact}
  add(rules,id,[820000]+deps.uniq)
end
[650,651].each{|i|add(rules,i,[820003,800000]+ids+ids.map{|id|801000+id+1})}
add(rules,1000650,[650,651])
Dir.mkdir(out)
File.write("#{out}/premises.json",JSON.pretty_generate(premises))
def close(rs)
  seen={}
  loop do
    n=seen.size
    rs.each{|r|seen[r["head"]]=true if r["current"] && r["needs"].all?{|i|seen[i]}}
    return seen.keys if seen.size==n
  end
end
tests=[nil,*premises.keys,800000,*ids.map{|i|801001+i}]
testcases=tests.map{|id|{dropIds:[id].compact,kept:close(rules.reject{|r|r["head"]==id})}}
raise unless testcases.map{|c|c[:kept].include?(1000650)}==[true]+[false]*(tests.size-1)
file="#{out}/cuts.json"
File.write(file,JSON.generate([rules,testcases]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Withdraw.lean"),file)
raise log[0,500] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*tests.size
links=[{slot:651,groups:[1000650],cert:entry}]
path="#{out}/guard.json"
File.write(path,JSON.generate([rules,[testcases.first[:kept],[entry["requires"],links]]]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"GuardedEntry.lean"),path)
raise log[0,500] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]
p [calls.size,ids.size,tests.size,tests.size-1]
