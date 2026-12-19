require_relative "forward_catalog"
require_relative "send_path"
require "prism"
app,facts,root,proof,out=ARGV
pin(proof,"7ca236edac037b43e9a707e9fa45abe758635de5c8124fcb95b2e71a8e523a53")
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
ns=f["namespaces"].to_h{|x|[x["name"],x]}
hosts=f["models"].map{|x|x["name"]}
assoc=f["models"].find{|m|m["name"]=="Oauth::AccessToken"}["associations"].select{|x|x["name"]=="refresh_token"}
raise unless assoc.one? && assoc.first.fetch_values("macro","model","optional","collection")==["belongs_to","Oauth::RefreshToken",true,false]
pin("tmp/r91/tx8/inventory.rb","8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc")
require File.expand_path("tmp/r91/tx8/inventory")
a,b=JSON.parse(pin("#{root}/effective/effective.json","66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628"))
raise unless a==b
sig=catalog(root)
raise unless branches(sig.fetch("::Oauth::AccessToken#refresh_token")[1])==["() -> ::Oauth::RefreshToken?"]
result=[]
sites=[]
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  src=File.read("#{app}/#{path}")
  ast=Prism.parse(src)
  raise unless ast.success?
  Inventory.walk(ast.value) do |d,o,s|
    calls=[]
    d.breadth_first_search do |x|
      calls<<x if Prism::CallNode===x && %i[update_column update_columns increment! decrement!].include?(x.name)
      false
    end
    next if calls.empty?
    sites.concat(calls.map{|x|[path,x.location.start_line]})
    tail=d.body.body.last
    guard=Prism::IfNode===tail && !tail.subsequent
    tail=tail.statements.body.last if guard
    next unless calls.include?(tail)
    raise if s || d.parameters || d.breadth_first_search{|x|%i[return_node break_node retry_node redo_node rescue_node ensure_node].include?(x.type)}
    possible=hosts.select{|h|walk(ns,h).include?(o)}
    raise possible.inspect unless possible.one?
    host="::"+possible.first
    targets=calls.map do |x|
      raise unless !x.block && x.name==:update_column && x.arguments.arguments.size==2
      if x.receiver
        raise unless x==tail && x.safe_navigation? && x.receiver.slice=="refresh_token" && Prism::CallNode===x.receiver && o=="Oauth::AccessToken"
        "::Oauth::RefreshToken"
      else
        host
      end
    end
    key=["::"+o,"false",d.name.to_s]
    hits=b.select{|x|JSON.parse(JSON.parse(x["key"]).first).drop(1)==key}
    raise unless hits.one? && hits.first["branches"].one?
    ret=RBS::Parser.parse_method_type(hits.first["branches"].first).type.return_type.to_s
    result<<{key:,host:,targets:,guard:,safe:tail.safe_navigation?,ret:,path:,line:tail.location.start_line}
  end
  [path,Digest::SHA256.hexdigest(src)]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
raise unless sites.uniq.size==5 && result.size==3
p result
File.write(out,JSON.generate(result))
