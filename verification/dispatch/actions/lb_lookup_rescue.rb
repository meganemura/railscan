require_relative "rescue_scope"
require "json"
require "digest"
root,ledger,out=ARGV
path="app/models/story.rb"
text=File.read(root+"/"+path)
evidence=JSON.parse(File.read(ledger))
raise unless Digest::SHA256.hexdigest(text)==evidence["inputs"].fetch(path)
read=->(k){JSON.parse(File.read("#{root}/#{k}.json"))["files"].find{|f|f["path"]==path}}
row=read["projection"]
errors=row["diagnostics"]-read["baseline"]["diagnostics"]
one=->(a){raise a.size.to_s unless a.one?;a.first}
sites=[]
RescueScope.walk(Prism.parse(text).value){|n,o,h|sites<<[n,o,h]}
hold=ENV["HOLD"].to_s.split(",")
hold |= evidence.fetch("evidence").flat_map{|e|e.fetch("lost")}
rows=errors.map do |d|
  l,c=d["start"].values_at("line","column")
  node,owner,handler=one[sites.select{|n,_,_|n.name==:attributes && n.message_loc.start_line==l && n.message_loc.start_column==c}]
  raise unless d["code"]=="Ruby::NoMethod" && d.dig("call","receiver_type")=="(::Nokogiri::XML::Node | nil)"
  raise unless node.receiver.name==:at_css
  deps=%w[ordinary_nil_missing standard_rescue]
  via=nil
  unless handler
    entry=one[evidence["direct"].select{|p,_,m,_|p==path && m==owner}]
    via=entry[1]
    _,_,handler=one[sites.select{|n,_,_|n.location.start_line==via && n.name.to_s==owner}]
    caller=one[row["calls"].select{|q|q["method_name"]==owner && q.dig("start","line")==via}]
    raise unless caller["method_decls"]==["::Story#"+owner]
    deps+=%w[private_req ordinary_send no_other_entries stable_owners]
  end
  raise unless handler
  {l:,c:,owner:,via:,handler:,deps:,lost:deps & hold,diagnostic:d,exception:"NoMethodError"}
end
raise unless rows.size==4 && rows.count{|e|e[:via]}==1
File.write(out,JSON.generate({rows:,verified:false,suppress:false}))
p rows.count{|r|r[:lost].empty?}
