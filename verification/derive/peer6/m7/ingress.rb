require_relative "mint_replay"
require "open3"
root,table,out=ARGV
base=pin(table,"0f529e28690b46354ee56f73740dde9d38b655a8fbbce1eb212701a18dd922bc").lines
pins=DATA.readlines.to_h{|line|sha,path=line.split;[path,sha]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
# Formal identities in the pinned inventory. Actuals are read independently.
calls={
  exchange_for_mcp_server!: [461,{}],
  find_by_raw_code: [477,{}],
  find_by_raw_device_code: [619,{}],
  audience_for: [679,{}],
  find_presented!: [709,{client:708,audience:707}],
  redeem!: [nil,{client:489,redirect_uri:491,code_verifier:490,audience:488}],
  verify_presentation!: [nil,{client:495,redirect_uri:497,code_verifier:496,audience:494}]
}
edges=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  ast=Prism.parse(File.binread(path))
  raise path unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && calls.key?(n.name)
    file=path.delete_prefix("#{root}/")
    raise file unless pins.key?(file)
    next if n.slice=="grant.redeem!" && n.location.start_line==69
    pos,kw=calls.fetch(n.name)
    args=n.arguments.arguments.dup
    values={}
    values[pos]=args.shift if pos
    unless kw.empty?
      hash=args.shift
      raise unless Prism::KeywordHashNode===hash && hash.elements.size==kw.size
      hash.elements.each{|pair|values[kw.fetch(pair.key.unescaped.to_sym)]=pair.value}
    end
    raise unless args.empty? && values.keys.compact.sort==[pos,*kw.values].compact.sort
    values.each do |dst,x|
      src=case x
      when Prism::InstanceVariableReadNode
        2 if x.name==:@client
      when Prism::LocalVariableReadNode
        calls.fetch(:redeem!).last.fetch(x.name) if n.name==:verify_presentation!
      when Prism::CallNode
        if x.slice=="requested_audience"
          3
        elsif x.slice.match?(/\Aparams\[:\w+\]\z/)
          1
        end
      end
      raise x.slice unless src
      edges<<{src:src,dst:dst,file:file,line:n.location.start_line,call:n.slice,actual:x.slice}
    end
  end
end
raise unless edges.size==16
Dir.mkdir(out)
def check(out,edges,key)
  path="#{out}/#{key}.json"
  File.write(path,JSON.pretty_generate(edges))
  log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Ingress.lean"),path)
  raise log unless status.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last).to_h
end
p result=check(out,edges,:all)
raise unless result.size==15
forms={462=>[461],478=>[477],620=>[619],680=>[679],710=>[709,708,707],
       492=>[489,491,490,488],498=>[495,497,496,494]}
def slot(base,i)
  base.fetch(i-1).chomp.split("\t")
end
def emit(out,key,base,types,forms)
  slots=base.dup
  types.each do |i,ty|
    raise unless slot(base,i).last=="untyped"
    slots[i-1]=slots[i-1].sub(/untyped$/,ty)
  end
  expected=[]
  forms.each do |ret,ids|
    next unless ids.all?{|i|types.key?(i)}
    o,s,m,k,t=slot(base,ret)
    raise unless k=="return" && t!="untyped"
    args=ids.map do |i|
      a,b,c,d,v=slot(slots,i)
      raise unless [a,b,c]==[o,s,m]
      if [492,498,710].include?(ret) && i!=709
        "#{[488,707].include?(i) ? '?' : ''}#{d}: #{v}"
      else
        v
      end
    end
    kind=[680,492,498].include?(ret) ? "module" : "class"
    sig="(#{args.join(', ')}) -> #{t.include?('|') ? "(#{t})" : t}"
    expected<<[kind,o,s=="true" ? :singleton : :instance,m,ret==498 ? :private : nil,sig]
  end
  file="#{out}/#{key}"
  File.write("#{file}.tsv",slots.join)
  text=expected.group_by{|e|e.take(2)}.map do |(kind,o),members|
    body=members.map{|_,_,s,m,v,sig|"  #{'private ' if v}def #{'self.' if s==:singleton}#{m}: #{sig}\n"}.join
    "#{kind} #{o}\n#{body}end\n"
  end.join
  File.write("#{file}.rbs",text)
  read=RBS::Parser.parse_signature(File.read("#{file}.rbs")).last.flat_map do |decl|
    decl.members.map do |f|
      raise unless f.overloads.one?
      [decl.class.name.split("::").last.downcase,decl.name.to_s,f.kind,f.name.to_s,f.visibility,f.overloads.first.method_type]
    end
  end
  raise unless read==expected.map{|*head,sig|head+[RBS::Parser.parse_method_type(sig)]}
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [key,read.size,data.count{|l|l.last!="untyped"},data.group_by{|l|l.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,returns:forms,
  sources:{1=>"absent or flat string parameter (no arrays, files, nested values or non-string JSON)",2=>[555,"fresh controller and no other writes"],3=>[753]},
  assumptions:["complete application call edges","dispatch as pinned","unchanged formal values","keyword identity","prior return contracts"]}))
emit(out,:all,base,result,forms)
[1,2,3].each do |cut|
  changed=edges.map{|e|e[:src]==cut ? e.merge(src:0) : e}
  held=check(out,changed,cut)
  raise unless held.all?{|i,t|result[i]==t} && held.size==[nil,6,12,12][cut]
  emit(out,cut,base,held,forms)
end
mixed=check(out,edges+[{src:2,dst:490}],:mixed)
raise unless result.keys-mixed.keys==[490,496]
emit(out,:mixed,base,mixed,forms)
__END__
96bef6c225b05fd5eb6ee95b31f5cdd0421c4a70f35eab07fe514011ec12a34d  app/controllers/oauth/base_controller.rb
9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d  app/controllers/oauth/authorizations_controller.rb
4c152a7a555e9fdc18c2366db484480beb16b0bfe7f5157713b0dd256bbe7a76  app/controllers/oauth/tokens_controller.rb
dc9977c8c5133f0c2e371395c336ebd0c0fdde411beb7721e44dbfb6942af4a1  app/models/oauth/authorization_code.rb
8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52  app/models/oauth/device_grant.rb
07719da62b0ac9f7c509fd441cfc3942c20bc3d2982829923008e1953e0d5b49  app/models/oauth/mcp_server.rb
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef  app/models/oauth/access_token.rb
57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88  app/models/oauth/refresh_token.rb
2e44db437195af2cbc9cb65618785dc43b1834fb6eaeb6797fff05cfb4d4f0a7  app/models/oauth/authorization_code/redemption.rb
