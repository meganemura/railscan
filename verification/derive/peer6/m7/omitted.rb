require "rbs"
require "json"
require "digest"
require "open3"
require "fileutils"
app,base,out=ARGV
def pinned_read(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  raw
end
path="oauth/error.rbs"
pinned_read("#{app}/app/models/oauth/error.rb","3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072")
src=pinned_read("#{base}/sig/#{path}","d42199aeefe12b3a50e4b6c2f1520d50029dedd7889990f6f1b2c3161cdba704")
expected,read=JSON.parse(pinned_read("#{base}/certificate.json","8f7b948ab82edc66491892cbd0d2673407bfa572ed90c4c41bb1e7e0139e000b"))
raise unless expected==read
def methods_of(src)
  decl=RBS::Parser.parse_signature(src).last.fetch(0)
  raise unless decl.name.to_s=="::Oauth::Error"
  defs=decl.members.grep(RBS::AST::Members::MethodDefinition)
  defs.to_h do |m|
    raise unless m.overloads.one?
    [[m.kind,m.name],m.overloads.first.method_type]
  end.tap{|h|raise unless h.size==defs.size}
end
def decode(src)
  ms=methods_of(src)
  init,reader,record=[:initialize,:description,:as_json].map{|k|ms.fetch([:instance,k]).type}
  raise unless init.optional_positionals.map{|a|[a.name,a.type.to_s]}==[[:description,"::String"]]
  raise unless ["::String","::String?"].include?(reader.return_type.to_s)
  r=record.return_type
  raise unless r.fields.fetch(:error).to_s=="::String" &&
    (r.fields.keys+r.optional_fields.keys).sort==[:error,:error_description] &&
    r.fields.merge(r.optional_fields).fetch(:error_description).to_s=="::String"
  {mayOmit:true,readerNullable:reader.return_type.is_a?(RBS::Types::Optional),
    fieldOptional:r.optional_fields.key?(:error_description)}
end
def nullable(src)
  src.sub(/(def description: .* -> ::String)$/, '\1?')
end
def optional(src)
  src.sub(", error_description:",", ?error_description:")
end
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
dest="#{out}/sig/#{path}"
File.write(dest,optional(nullable(src)))
edited=File.read(dest)
inputs=[src,nullable(src),optional(src),edited].map{|s|decode(s)}
file="#{out}/checks.json"
File.write(file,JSON.pretty_generate(inputs))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Omitted.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[false,false,false,true]
ms=methods_of(edited)
changed=[]
expected.each do |e|
  file,owner,side,name=JSON.parse(e["key"])
  next unless file==path && side=="false"
  old=e["branches"].fetch(0)
  fresh=case name
  when "description" then old+"?"
  when "as_json" then optional(old)
  else old
  end
  changed<<name if fresh!=old
  e["branches"]=[fresh]
  e2=read.find{|x|x["key"]==e["key"]}
  e2["branches"]=[ms.fetch([:instance,name.to_sym]).to_s]
end
raise unless changed.sort==%w[as_json description] && expected==read
File.write("#{out}/certificate.json",JSON.generate([expected,read]))
rows=JSON.parse(pinned_read("#{base}/decoded.json","abbde00ca8f4591ebbf29f29d168e3b43efc7c38ca3a363ee1663ca14bcf9033"))
rules={646=>["{ error: ::String, ?error_description: ::String }","compact omits nil description",648],
       648=>["::String?","omitted description defaults to nil, no later writes",651]}
rules.each do |id,(ty,*)|
  row=rows.fetch(id-2)
  name=row.fetch("key")[2]
  raise unless row["line"]==id && ms.fetch([:instance,name.to_sym]).type.return_type.to_s==ty
  row.merge!("type"=>ty,"decoded"=>ty)
end
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,source:Digest::SHA256.file("#{app}/app/models/oauth/error.rb").hexdigest,
  requires:["ordinary initialization with Symbol and optional supplied String","no allocation bypass or intervening write","standard compact and Symbol#to_s"]}))
