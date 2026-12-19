require "prism"
require "digest"
require "rbs"
require "json"
require "open3"

root,table,out,*cut=ARGV
raise unless Digest::SHA256.file(table).hexdigest=="97e4c0bccf113677a210d68a8df36a35d5678d3511a0dabe209adaa6696d969d"
slots=File.readlines(table,chomp:true).map{|line|line.split("\t")}
Dir.mkdir(out)
pins=DATA.readlines.to_h{|line|sha,path=line.split;[path,sha]}
defs={}
writes=[]
names=%w[raw_token raw_code raw_device_code raw_approval_code]
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  rel=path.delete_prefix("#{root}/")
  data=File.binread(path)
  sha=Digest::SHA256.hexdigest(data)
  raise rel if pins.key?(rel) && pins[rel]!=sha
  tree=Prism.parse(data)
  raise rel unless tree.success?
  visit=lambda do |n,owner,method|
    case n
    when Prism::ClassNode,Prism::ModuleNode
      owner="::"+n.constant_path.slice
    when Prism::DefNode
      method=n
      raise n.slice if names.include?(n.name.to_s.delete_suffix("="))
    when Prism::InstanceVariableWriteNode
      raise n.slice if names.include?(n.name.to_s.delete_prefix("@"))
    when Prism::CallNode
      if n.name==:attr_accessor && !n.receiver
        n.arguments&.arguments&.grep(Prism::SymbolNode)&.each do |arg|
          next unless names.include?(arg.unescaped)
          key=[owner,arg.unescaped]
          raise if defs.key?(key) || !pins.key?(rel)
          defs[key]={owner:owner,name:arg.unescaped,definition:[rel,sha,arg.location.start_offset],sources:[]}
        end
      elsif n.name.to_s.end_with?("=") && names.include?(n.name.to_s.chop)
        raise rel unless pins.key?(rel) && method
        field=n.name.to_s.chop
        rhs=n.arguments.arguments.fetch(0)
        receiver=n.receiver.slice
        dependency=case receiver
        when "it"
          assign=method.body.body.first
          raise unless Prism::LocalVariableWriteNode===assign && assign.name.to_s==field && rhs.slice==field
          tap=method.body.body.last
          raise unless tap.name==:tap && tap.receiver.name==:create! && tap.block.body.body==[n]
          generator=assign.value
          raise unless generator.receiver.slice=="Oauth::TokenGenerator"
          k=["::Oauth::TokenGenerator","false",generator.name.to_s,"return","::String"]
          "slot:#{slots.index(k).succ}"
        when "self"
          raise unless method.name==:approve! && rhs.slice=="raw_approval_code" &&
            method.body.body.first.slice=="raw_approval_code = self.class.generate_code"
          "generate_code"
        when "successor"
          raise unless owner=="::Oauth::RefreshToken::Rotation" && method.name==:successor_for_retry! &&
            rhs.slice=="decrypted_successor_raw_token" && method.body.body.first.slice=="successor = replaced_by"
          "retry_string_or_nil"
        else raise n.slice
        end
        dest=receiver=="successor" ? "::Oauth::RefreshToken" : owner
        writes<<[[dest,field],{id:"#{sha}:#{n.location.start_offset}:#{n.location.end_offset}",
          nullable:receiver=="successor",dependency:dependency,path:rel,method:method.name}]
      end
    end
    n.compact_child_nodes.each{|c|visit.call(c,owner,method)}
  end
  visit.call(tree.value,nil,nil)
end
raise unless defs.size==6 && writes.size==7
writes.each{|key,w|defs.fetch(key)[:sources]<<w}
raise unless (cut-writes.map{|_,w|w[:dependency]}).empty?
kept=defs.values.reject{|d|d[:sources].any?{|s|cut.include?(s[:dependency])}}
File.write("#{out}/ledger.json",JSON.pretty_generate({pairs:defs.values,withdrawn:cut,
  premises:["standard accessor binding and tap","all writes enumerated including aliases, no reflection or mass assignment",
  "nil on allocation","generator results and local stability","retry decrypts only own string payloads or nil"]}))
File.write("#{out}/pairs.json",JSON.generate(kept))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Accessor.lean"),"#{out}/pairs.json")
raise log unless status.success? && !log.include?("sorryAx")
rbs=log.lines.drop_while{|line|line.start_with?("'Accessor.")}.join
File.write("#{out}/delta.rbs",rbs)
parsed=RBS::Parser.parse_signature(File.read("#{out}/delta.rbs")).last
raise unless parsed.size==kept.size
parsed.zip(kept).each do |d,p|
  raise unless d.name.to_s==p[:owner] && d.members.size==2
  value=p[:sources].any?{|s|s[:nullable]} ? "::String?" : "::String"
  d.members.zip([["","() -> ::String?","::String?"],["=","(#{value}) -> #{value}",value]]).each do |m,(suffix,signature,ty)|
    name=p[:name]+suffix
    raise unless m.kind==:instance && m.name.to_s==name && m.overloads.one? &&
      m.overloads.first.method_type==RBS::Parser.parse_method_type(signature)
    key=[p[:owner],"false",name,"return","untyped"]
    raise unless slots.count(key)==1
    slots.fetch(slots.index(key))[-1]=ty
  end
end
File.write("#{out}/envelopes.tsv",slots.map{|r|r.join("\t")+"\n"}.join)
a=slots.drop(1)
p [cut,a.size,a.count{|r|r.last!="untyped"},a.group_by{|r|r.take(3)}.values.map{|rs|rs.map{|r|r.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :complete}}.tally]
__END__
b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8  app/models/api_token.rb
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef  app/models/oauth/access_token.rb
dc9977c8c5133f0c2e371395c336ebd0c0fdde411beb7721e44dbfb6942af4a1  app/models/oauth/authorization_code.rb
8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52  app/models/oauth/device_grant.rb
57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88  app/models/oauth/refresh_token.rb
d8ed546800a5baf5c32cbaca3cb38c2d71d819384476336affe0bba148a84f70  app/models/oauth/refresh_token/rotation.rb
