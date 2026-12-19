require_relative "mint_replay"
require "open3"
root,prior,out=ARGV
base=pin(prior,"e7d959816efac34622c60ea169e33cd50ad7fca33e0cde65c0a0f4a23f215216").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
header_path="app/controllers/concerns/authentication/token_lookup.rb"
decls=definitions(Prism.parse_file("#{root}/#{header_path}").value).select{|o,n|o=="::Authentication::TokenLookup" && n.name==:bearer_token}
raise unless decls.one? && !decls.first.last.parameters
body=decls.first.last.body.body
expr=body.first
raise unless body.one? && expr.name==:[] && expr.receiver.slice=="request.authorization.to_s" &&
  expr.arguments.arguments.map(&:slice)==['/\ABearer (.+)\z/i','1'] && !expr.block
raise unless base[147].chomp.split("\t")==%w[::Authentication::TokenLookup false bearer_token return untyped]
# Expected direct sites for this revision, including both same-name class methods.
sites={
  "token_lookup"=>{4=>[4,463],20=>[4,86]},
  "revocations_controller"=>{10=>[5,705],12=>[5,465],14=>[5,86]},
  "access_token"=>{40=>[463,465],50=>[461,463]},
  "refresh_token"=>{47=>[709,705]},
  "tokens_controller"=>{75=>[5,709],86=>[5,461]}
}
edges=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |p|
  ast=Prism.parse(File.binread(p))
  raise unless ast.success?
  todo=[ast.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && %i[find_active_by_raw_token find_by_raw_token exchange_for_mcp_server! find_presented!].include?(n.name)
    rel=p.delete_prefix("#{root}/")
    raise rel unless pins.key?(rel)
    line=n.location.start_line
    src,dst=sites.fetch(File.basename(p,".rb")).delete(line)
    raise n.slice unless dst && base.fetch(dst-1).split("\t")[2]==n.name.to_s
    arg=n.arguments.arguments.first.slice
    raise arg unless case src
    when 4 then arg=="bearer_token"
    when 5 then arg.match?(/\Aparams\[:(token|subject_token|refresh_token)\]\z/)
    else arg==base.fetch(src-1).split("\t")[3]
    end
    edges<<{src:src,dst:dst,path:rel,line:line,call:n.slice}
  end
end
raise unless sites.values.all?(&:empty?)
def check(edges,out,key)
  path="#{out}/#{key}.json"
  File.write(path,JSON.pretty_generate(edges))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"RequestValue.lean"),path)
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last).sort
end
all=check(edges,out,"all")
raise unless all==[86,461,463,465,705,709]
raise unless check(edges+[{src:0,dst:461}],out,"external")==[86,705,709]
raise unless check(edges+[{src:465,dst:463}],out,"cycle")==[86,461,705,709]
alias_name="oauth_request_value"
definition="type #{alias_name} = nil | ::String | bool | ::Integer | ::Float | ::ActionController::Parameters | ::Array[::#{alias_name}]"
ledger={pins:pins,profile:definition,requires:["complete direct dispatch","Rails converted JSON or form values, no uploads","normal String regexp capture","unchanged forwarding","no additional seed on an internal node","retained result contracts and 707/708"],replacements:[86,461,709]}
File.write("#{out}/ledger.json",JSON.pretty_generate(ledger))
# Only the token keys change here. Other form keys retain their prior profile.
[:expanded,:unknown].each do |mode|
  slots=base.dup
  groups={}
  all.each do |i|
    o,s,m,_,old=slots[i-1].chomp.split("\t")
    raise unless old==([86,461,709].include?(i) ? "::String?" : "untyped")
    slots[i-1]=slots[i-1].sub(/\S+$/,mode==:expanded ? "::#{alias_name}" : "untyped")
    next if mode==:unknown
    returns=slots.map{|l|l.chomp.split("\t")}.select{|r|r.take(4)==[o,s,m,"return"]}
    raise unless returns.one? && returns.first.last!="untyped"
    extra=i==709 ? ", client: ::Oauth::Client?, ?audience: ::String?" : ""
    (groups[o]||={})[m]="(::#{alias_name}#{extra}) -> (#{returns.first.last})"
  end
  slots[147]=slots[147].sub(/untyped$/,"::String?")
  header="module ::Authentication::TokenLookup\n  def bearer_token: () -> ::String?\nend\n"
  body=groups.map{|o,ms|"class #{o}\n"+ms.map{|m,t|"  def self.#{m}: #{t}\n"}.join+"end\n"}.join
  text=(mode==:expanded ? definition+"\n" : "")+header+body
  path="#{out}/#{mode}"
  File.write("#{path}.rbs",text)
  File.write("#{path}.tsv",slots.join)
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  if mode==:expanded
    a=ds.shift
    raise unless a.name.to_s==alias_name && a.type==RBS::Parser.parse_type(definition.split(" = ").last)
  end
  h=ds.shift
  raise unless h.name.to_s=="::Authentication::TokenLookup" && h.members.one? &&
    h.members.first.name==:bearer_token && h.members.first.overloads.first.method_type==RBS::Parser.parse_method_type("() -> ::String?")
  ds.each do |d|
    expected=groups.delete(d.name.to_s)
    d.members.each do |f|
      raise unless f.kind==:singleton && f.overloads.one? &&
        f.overloads.first.method_type==RBS::Parser.parse_method_type(expected.delete(f.name.to_s))
    end
    raise unless expected.empty?
  end
  raise unless groups.empty?
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [mode,data.count{|l|l.last!="untyped"},data.group_by{|l|l.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
__END__
49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250  app/controllers/concerns/authentication/token_lookup.rb
6f83151d05bf9a6ec0f054dc05a9e61875f361e21fcf15fb569cc56323f363f6  app/controllers/oauth/revocations_controller.rb
4c152a7a555e9fdc18c2366db484480beb16b0bfe7f5157713b0dd256bbe7a76  app/controllers/oauth/tokens_controller.rb
b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8  app/models/api_token.rb
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef  app/models/oauth/access_token.rb
57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88  app/models/oauth/refresh_token.rb
