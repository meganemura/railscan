require_relative "mint_replay"
require "open3"
root,ir,prior,out=ARGV
base=pin(prior,"5c4551eaa6b22905bc85ab853d4dba8067de789b4055b2e93bdc8a62ef302a15").lines
rows=JSON.parse(pin(ir,"e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
sources={}
edges=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |p|
  ast=Prism.parse(File.binread(p))
  raise unless ast.success?
  rel=p.delete_prefix("#{root}/")
  todo=[ast.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    if Prism::DefNode===n && pins.key?(rel)
      sources[[File.basename(p,".rb"),n.name.to_s]]=n
    elsif Prism::CallNode===n && ([:find_by_client_id,:find_pending_by_user_code].include?(n.name) ||
      (n.name==:resolve && n.receiver&.slice=="Oauth::Client"))
      raise rel unless pins.key?(rel)
      dst={resolve:571,find_by_client_id:554,find_pending_by_user_code:622}.fetch(n.name)
      arg=n.arguments.arguments.first.slice
      src=arg=="client_id" ? 571 : 5
      raise arg unless src==571 ? dst==554 : arg==(dst==622 ? "params[:user_code]" : "params[:client_id]")
      edges<<{src:src,dst:dst,path:rel,line:n.location.start_line}
    end
  end
end
raise unless edges.map{|e|e[:dst]}.tally=={554=>4,571=>1,622=>2}
def check(name,path)
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,name),path)
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last).sort
end
Dir.mkdir(out)
File.write("#{out}/edges.json",JSON.pretty_generate(edges))
raise unless check("RequestValue.lean","#{out}/edges.json")==[554,571,622]
ids=check("LookupGuard.lean",ir)
raise unless ids==[87,466,478,555,620,621,706]
sites={}
ids.zip(%w[api_token access_token authorization_code client device_grant device_grant refresh_token]).each do |i,file|
  m=base[i-1].split("\t")[2]
  a=MintReplay.new(pins.fetch("app/models/#{file=='api_token' ? '' : 'oauth/'}#{file}.rb"))
  a.match(sources.fetch([file,m]).body,rows.find{|r|r["line"]==i}.fetch("expr"))
  sites[i]=a.keys
end
client="::Oauth::Client?"
request="::oauth_request_value"
ledger={sites:sites,pins:pins,requires:["converted Rails request profile from expanded.rbs","no missing calls or dispatch changes","is_a? String reflects text","normal query contract for text locals","Concern inclusion and ClassMethods binding","abstract rescue branch coverage, standard uniqueness rescue lookup"],deps:{572=>[555,570],570=>["self Client","find_by! Client"]}}
File.write("#{out}/ledger.json",JSON.pretty_generate(ledger))
[:all,:no_request,:no_refresh,:no_find].each do |arm|
  additions={554=>request,570=>client,571=>request,572=>client,622=>request}
  additions.reject!{|_,t|t==request} if arm==:no_request
  additions.delete(570) if arm==:no_refresh
  additions.delete(572) if !additions[570] || arm==:no_find
  slots=base.dup
  additions.each do |i,t|
    raise unless slots[i-1].end_with?("\tuntyped\n")
    slots[i-1]=slots[i-1].sub(/untyped$/,t)
  end
  groups=[]
  {555=>554,621=>622,570=>nil,572=>571}.each do |ret,arg|
    next if (arg && !additions[arg]) || (arm==:no_find && ret==555)
    owner,s,m,k,t=slots[ret-1].chomp.split("\t")
    next if t=="untyped"
    raise unless k=="return"
    ty="(#{arg && additions[arg]}) -> (#{t})"
    groups<<[s=="true" ? "class" : "module",owner,s=="true" ? :singleton : :instance,m,ty]
  end
  path="#{out}/#{arm}"
  File.write("#{path}.tsv",slots.join)
  text=groups.map{|kind,o,s,m,ty|"#{kind} #{o}\n  def #{'self.' if s==:singleton}#{m}: #{ty}\nend\n"}.join
  File.write("#{path}.rbs",text)
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless ds.size==groups.size
  ds.zip(groups).each do |decl,(kind,o,s,m,ty)|
    f=decl.members.first
    raise unless decl.class.name.split("::").last.downcase==kind && decl.name.to_s==o &&
      decl.members.one? && f.kind==s && f.name.to_s==m && f.overloads.one? &&
      f.overloads.first.method_type==RBS::Parser.parse_method_type(ty)
  end
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [arm,ds.size,data.count{|l|l.last!="untyped"},data.group_by{|l|l.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
__END__
9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d  app/controllers/oauth/authorizations_controller.rb
96bef6c225b05fd5eb6ee95b31f5cdd0421c4a70f35eab07fe514011ec12a34d  app/controllers/oauth/base_controller.rb
0acfd17c466c9560f8c0040fc144068267e804123c801b9e400a102287177984  app/controllers/oauth/device_verifications_controller.rb
b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8  app/models/api_token.rb
7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890  app/models/oauth/client.rb
53d64cf64db7b83c10ead153320f1b510dcc998ab2b285428d4bcc50b1c9b810  app/models/oauth/client/metadata_document.rb
8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52  app/models/oauth/device_grant.rb
57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88  app/models/oauth/refresh_token.rb
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef  app/models/oauth/access_token.rb
dc9977c8c5133f0c2e371395c336ebd0c0fdde411beb7721e44dbfb6942af4a1  app/models/oauth/authorization_code.rb
