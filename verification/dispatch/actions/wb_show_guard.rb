require "json"
require "digest"
require "prism"
full,impl,out=ARGV
sha=Digest::SHA256.file(impl).hexdigest
raise unless sha=="3796e35b50925420ca69d53ceaf497535902d4b1b968b95d29ac3de448267c89"
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
f=JSON.parse(File.read(full+"/facts.json"))
hold=ENV.fetch("HOLD","").split(",")
t=f.fetch("templates").find{|r|r["path"]=="app/views/leafables/show.html.erb"}
tree=Prism.parse(t.fetch("code"))
raise unless tree.success?
rows=[]
tree.value.breadth_first_search do |n|
  next false unless Prism::IfNode===n
  p=n.predicate
  next false unless Prism::CallNode===p && p.receiver&.slice=="@leaf" && %i[page? section? picture?].include?(p.name)
  key=p.name.to_s.delete_suffix("?")
  n.statements.breadth_first_search do |call|
    next false unless Prism::CallNode===call && call.receiver&.slice=="@leaf" && [key,"leafable"].include?(call.name.to_s)
    loc=call.location.start_offset
    deps=["Leaf.lookup","association_consistency","#{key}.query","#{loc}.stable_receiver","#{loc}.stable_type"]
    candidates=if hold.intersect?(deps)
      nil
    else
      ["::"+key.capitalize]+(hold.include?("#{loc}.present") ? ["nil"] : [])
    end
    rows<<{guard:p.location.start_offset,read:loc,method:call.name,deps:,presence:"#{loc}.present",
      conditional:candidates,without_presence:candidates && (candidates+["nil"]).uniq}
    false
  end
  false
end
raise unless rows.size==8 && rows.map{|r|r[:read]}.uniq.size==8
File.write(out,JSON.pretty_generate({boot:,sha:,path:t["path"],rows:,verified:false,rename:false,
  assumption:"controller assigns Leaf; synchronous same binding including nested blocks; cache tracks discriminator",
  invalidation:"any possible intervening receiver/type/cache mutation invalidates corresponding site"}))
