require_relative "forward_catalog"
require "prism"
app,root,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","6b64a5da307583f21e47dd48fea80d265118bb177c5eeb0abfb824903a47ad83")).first
path="test/middleware/uploaded_script_guard_test.rb"
source="config/initializers/uploaded_script_guard.rb"
pin("#{app}/#{source}","a0723348dc4f73e3c13cf177a7475bd2544e19f74268b088770bf3fd3b36aadc")
tree=Prism.parse(pin("#{app}/#{path}","cdc9df6040ec31fa48d7e68bdf6e97c5a66ad0b635a27399b4dc901ab97c9402"))
raise unless tree.success?
ns=[tree.value]
ns.each{|x|ns.concat(x.compact_child_nodes)}
assign=ns.grep(Prism::LocalVariableWriteNode).select{|x|x.name==:app}
raise unless assign.one?
fn=assign.first.value
raise unless Prism::LambdaNode===fn && fn.slice=='->(env) { [ 200, { "content-type" => type }, [ "" ] ] }'
calls=ns.grep(Prism::CallNode).select{|x|x.slice=="UploadedScriptGuard.new(app)"}
raise unless calls.one?
n=calls.first
site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
raise unless audit["missing"]==[site]
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
env='{ "REQUEST_METHOD" => ::String, "PATH_INFO" => ::String }'
triple='[ ::Integer, { "content-type" => ::String }, ::Array[::String] ]'
File.write("#{out}/sig/uploaded_script_guard.rbs",<<~RBS,mode:"wx")
  class ::UploadedScriptGuard
    def initialize: (^(#{env}) -> #{triple} app) -> void
    def call: (#{env} env) -> #{triple}
  end
RBS
b,map=builder(out)
id=map.fetch("::UploadedScriptGuard")
ctor=b.build_singleton(id).methods.fetch(:new)
call=b.build_instance(id).methods.fetch(:call)
raise unless [ctor,call].all?{|m|bound(m,id.to_s) && m.method_types.one?}
new_type=ctor.method_types.first.type
raise unless new_type.return_type.to_s==id.to_s
callback=new_type.required_positionals.first.type.type
method=call.method_types.first.type
arg=callback.required_positionals.first.type
raise unless method.required_positionals.first.type==arg
types=lambda do |t|
  raise unless RBS::Types::Tuple===t && t.types.size==3 && RBS::Types::Record===t.types[1]
  [t.types[0].to_s,"headers",t.types[2].to_s]
end
response=callback.return_type
raise unless response.types[1]==method.return_type.types[1]
r={env:arg.fields.map{|k,v|[k,v.to_s]},callback:types.call(response),
   headers:response.types[1].fields.map{|k,v|[k,v.to_s]},output:types.call(method.return_type)}
bad=[r.merge(env:[]),r.merge(callback:r[:callback].reverse),r.merge(output:[]),r.merge(headers:[])]
file="#{out}/rows.json"
File.write(file,JSON.generate([r]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/CallbackTuple.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*4
audit["entries"]<<{site:site,deps:[path,source,"source","dispatch","effective_rbs","callback","headers"]}
audit["missing"].delete(site)
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
