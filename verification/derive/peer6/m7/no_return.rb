require_relative "origin_index"
require "fileutils"
require "rbs"
def pin(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  raw
end
app,base,out=ARGV
src=pin("#{app}/app/models/oauth/authorization_code/redemption.rb","2e44db437195af2cbc9cb65618785dc43b1834fb6eaeb6797fff05cfb4d4f0a7")
rows=JSON.parse(pin("#{base}/decoded.json","73e6035dd3171c994ab68e9e1825c3a375413b5597fd0451822165b2c6bd47fe"))
expected,actual=JSON.parse(pin("#{base}/certificate.json","68ccdfee983009c403ff68891083f8c5b5da16e7b682f637d8ffd47c154b38fc"))
r=rows.fetch(491)
raise unless r["line"]==493 && r["type"]=="untyped"
tree=Prism.parse(src)
raise unless tree.success?
hits=OriginIndex.index(tree.value).select{|_,(*k,d)|k==r["key"].take(3)}
raise unless hits.one?
span,parts=hits.first
node=parts.last
raise unless !node.parameters && node.body.body.size==2
pre,last=node.body.body
chain=[]
[:revoke_family,:refresh_token,:reload].each do |name|
  raise unless Prism::CallNode===pre && pre.name==name && !pre.arguments && !pre.block && pre.safe_navigation? == (name==:revoke_family)
  chain.unshift([pre.name,pre.safe_navigation?])
  pre=pre.receiver
end
raise unless pre.nil? && last.name==:raise && !last.receiver && !last.block && last.arguments.arguments.one?
arg=last.arguments.arguments.first
raise unless arg.receiver.slice=="Oauth::Error" && arg.name==:invalid_grant && !arg.block &&
  arg.arguments.arguments.one? && Prism::StringNode===arg.arguments.arguments.first
path=r["path"]
sig=pin("#{base}/sig/#{path}","07533d1c8055b853b23610fa95081930473d66b9578490bb204a715c4127b354")
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
old="() ?{ (?) -> untyped } -> untyped"
new_type=old.sub(/untyped$/,"bot")
anchor="  private def refuse_reuse: "
raise unless sig.lines.count(anchor+old+"\n")==1
dest="#{out}/sig/#{path}"
File.write(dest,sig.sub(anchor+old){anchor+new_type})
entry=expected.find{|e|JSON.parse(e["key"])==[path,*r["key"].take(3)]}
raise unless entry["branches"]==[old]
entry["branches"]=[new_type]
decl=RBS::Parser.parse_signature(File.read(dest)).last.find{|c|c.name.to_s==r["key"].first}
ms=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name==:refuse_reuse && m.kind==:instance}
raise unless ms.one? && ms.first.visibility==:private && ms.first.overloads.one?
mt=ms.first.overloads.first.method_type
raise unless mt.type.return_type.is_a?(RBS::Types::Bases::Bottom)
actual.find{|e|e["key"]==entry["key"]}["branches"]=[mt.to_s]
raise unless actual==expected
r.merge!("type"=>"bot","status"=>"no_normal_exit","decoded"=>"bot")
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/certificate.json",JSON.generate([expected,actual]))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{493=>["bot","RaiseChain.never"]},span:span,chain:chain,
  requires:["exact body/lowering and call binding, standard Kernel raise, no catch or dynamic interception"],
  credit:false}))
