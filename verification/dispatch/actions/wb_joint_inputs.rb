require "rbs"
require "digest"
require "fileutils"
require "json"
root,full,peer,base,out=ARGV
raise if File.exist?(out)
digest=Digest::SHA256.file(peer).hexdigest
raise unless digest=="fff0077349a27877deef70442cf0eff4d677a5039a60b25b0146d4e6be129032"
data=JSON.parse(File.read(peer))
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot==data.fetch("boot")
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
changes={}
FileUtils.cp_r(base,out)
def locate(src,key)
  owner,kind,name=key
  decl=RBS::Parser.parse_signature(src).last.select { _1.name.to_s=="::"+owner }
  raise unless decl.one?
  defs=decl.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind.to_s==kind && _1.name.to_s==name }
  raise unless defs.one? && defs.first.visibility==:private && defs.first.overloads.one? && !defs.first.overloading?
  defs.first.overloads.first.method_type
end
{"DemoContent"=>["demo_content",%w[load_section load_markdown_pages]],
 "Oauth::Client"=>["oauth/client",%w[loopback? private_use_scheme?]]}.each do |owner,(stem,names)|
  next if ENV["REVOKE"]==owner
  path="app/models/#{stem}.rb"
  raise unless files.fetch(path)==Digest::SHA256.file(root+"/"+path).hexdigest
  dest=out+"/"+stem+".rbs"
  original=File.read(full+"/sig/sigfactory/"+stem+".rbs")
  src=File.read(dest)
  names.each do |name|
    rows=data.fetch("rows").select { _1["key"].first==owner && _1["key"].last==name }
    raise unless rows.one?
    row=rows.first
    key=row.fetch("key")
    before=locate(original,key)
    local=locate(src,key)
    remote=RBS::Parser.parse_method_type(row.fetch("after"))
    raise unless row["boot"]==boot && row["before"]==before.location.source
    param=local.type.required_positionals.fetch(0).type.location
    replacement=remote.type.required_positionals.fetch(0).type.location.source
    raise unless param.source=="untyped" && replacement!="untyped"
    ret=local.type.return_type.location.source
    raise unless ret!="untyped" && ["untyped",ret].include?(remote.type.return_type.location.source)
    raise unless local.location.source==row["before"].sub(/ -> untyped\z/," -> "+ret)
    local_source=local.location.source
    replacement="("+replacement+")" if remote.type.required_positionals.first.type.is_a?(RBS::Types::Union)
    src[param.start_pos...param.end_pos]=replacement
    joined=locate(src,key).location.source
    raise unless joined==row["after"].sub(/ -> untyped\z/," -> "+ret)
    changes[owner+"."+name]={row:,source:files[path],local:local_source,joined:}
  end
  File.write(dest,src)
end
File.write(out+".json",JSON.generate({boot:,digest:,changes:,verified:false,rename:false,
 assumes:["private caller sets closed","same dispatch and peer input reports remain valid"]}))
p changes.keys
