# Frozen normal-return paths. Keep every other call, including rescue arms.
require "json"
require "digest"
require "prism"
facts,root,report,out=ARGV
boot,doc=[facts,report].map{|p| JSON.parse(File.read(p))}
sha=->(p){Digest::SHA256.file(p).hexdigest}
one=->(xs){raise xs.size.to_s unless xs.one?;xs.first}
sources={}
lookup=lambda do |stem,digest|
  path="app/controllers/#{stem}.rb"
  src=File.join(root,path)
  raise unless sha[src]==digest && boot.dig("inputs","files",path)==digest
  sources[path]=digest
  file=one[doc["files"].select{|f|f["path"]==path}]
  ast=Prism.parse_file(src)
  raise unless ast.success?
  lambda do |line,name,decl|
    c=one[file["calls"].select{|x|x.dig("start","line")==line && x["method_name"]==name}]
    raise unless c["kind"]=="typed" && c["method_decls"]==[decl]
    node=ast.value.breadth_first_search{|n|Prism::CallNode===n && n.name.to_s==name && n.location.start_line==line && n.location.start_column==c.dig("start","column")}
    raise unless node
    [c,node,path]
  end
end
edges=[]
project=lambda do |producer,target,expr,type,deps|
  c,n,path=target
  raise unless !n.receiver && one[n.arguments.arguments].slice==expr
  arg=one[c["arguments"]]
  raise unless arg["type"]=="untyped"
  deps+=["stable_dispatch","normal_return","source:"+path,"source:"+producer.last]
  lost=deps & ENV["HOLD"].to_s.split(",")
  edges<<{path:,at:c["start"],target:c["method_decls"],expr:,type:,producer:producer.first["method_decls"],origin:producer.first["start"],deps:,lost:}
  arg["type"]=type if lost.empty?
end
session=lookup["sessions_controller","ac9147cad83b9ab74d60c7ceb06d692f6df315d7cd0a51a2acf46d43bde31bda"]
create=lookup["users_controller","2e7b5ea90a604ea74fb213e6e0519f9a7679379f231b9db8c19e53c311d094be"]
sink="::Authentication#start_new_session_for"
auth=session[11,"authenticate_by","::ActiveRecord::Relation#authenticate_by"]
model=auth.first.fetch("receiver_type").delete_suffix("::ActiveRecord_Relation")
raise unless model=="::User"
project[auth,session[12,"start_new_session_for",sink],"user",model,["authenticate_by:model_or_nil","truthy_assignment"]]
new_user=create[18,"create!",model+".create!"]
raise unless new_user.first["return_type"]==model && new_user.first["arguments"].first["type"]=="::ActionController::Parameters"
project[new_user,create[19,"start_new_session_for",sink],"@user",model,["single_attributes","immediate_ivar_read"]]
owner="::Users::ProfilesController"
host=one[boot["controllers"].select{|c|c["name"]==owner}]
cb=one[host["callbacks"].select{|c|c["method"]=="set_user"}]
raise unless cb["conditional"]==false && cb["only"].nil? && cb["except"]==[]
routes=boot["routes"].select{|r|r["controller"]==owner && r["action"]=="update"}
raise unless routes.size==2 && routes.none?{|r|r["reason"]}
scope=lookup["concerns/user_scoped","76656c472bb23df1c53e5f44f30249c7536c3c5d5f578fd7943a2652adeed4dd"]
profile=lookup["users/profiles_controller","483292b97a91d2f9c8a2f26cfbc8f1a1a2f31ab6da229cc5bb84251cdfabb137"]
find=scope[10,"find",model+"::ActiveRecord_Relation#find"]
raise unless find.first["return_type"]==model
project[find,profile[20,"render_errors",owner+"#render_errors"],"@user.errors.full_messages","::Array[::String]",
  ["routes_only","UserScoped#set_user","scalar_id","no_intervening_write:@user","ActiveModel::Errors#full_messages:string_array","standard_messages"]]
File.write(out,JSON.generate(doc))
File.write(out+".edges",JSON.generate({edges:,sources:,inputs:[sha[facts],sha[report]],verified:false,rename:false}))
