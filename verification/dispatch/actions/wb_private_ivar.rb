# Separate the callback entry premise from ordinary local sequencing.
require "json"
require "digest"
require "prism"
facts,root,report,out=ARGV
sha=->(p){Digest::SHA256.file(p).hexdigest}
raise unless sha[facts]=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
boot=JSON.parse(File.read(facts))
doc=JSON.parse(File.read(report))
edges=[]
hold=ENV["HOLD"].to_s.split(",")
plans=[
 ["books","cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
 "::BooksController","update","set_book","@book",81,"::Book::ActiveRecord_Relation#find",
 ["routes_only","scalar_id","before_chain","format_self"],{55=>"update_accesses",64=>"render_errors"}],
 ["oauth/authorizations","9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d",
 "::Oauth::AuthorizationsController","set_client","set_client","@client",66,
 "::Oauth::Client::MetadataDocument::ClassMethods#resolve",["params_interval"],{68=>"refuse_unusable_client"}]
]
one=->(xs){raise xs.size.to_s unless xs.one?;xs.first}
plans.each do |stem,digest,owner,action,writer,ivar,line,producer,premises,uses|
  path="app/controllers/#{stem}_controller.rb"
  raise unless sha[File.join(root,path)]==digest && boot.dig("inputs","files",path)==digest
  file=one[doc["files"].select{|f|f["path"]==path}]
  body=Prism.parse_file(File.join(root,path)).value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==action}
  routes=[]
  if writer!=action
    routes=boot["routes"].select{|r|r["controller"]==owner && r["action"]==action}
    raise unless routes.size==2 && routes.none?{|r|r["reason"]}
    host=one[boot["controllers"].select{|c|c["name"]==owner}]
    chain=one[host["callbacks"].select{|c|c["method"]==writer}]
    raise unless !chain["conditional"] && chain["only"].include?(action) && chain["except"].empty?
  end
  assign=one[file["assignments"].select{|a|a["name"]==ivar && a["method_name"]==writer && a.dig("start","line")==line}]
  source=one[file["calls"].select{|c|c.dig("start","line")==line && c["method_decls"]==[producer]}]
  type=source.fetch("return_type")
  raise unless source["kind"]=="typed" && type==assign["type"] && !type.include?("untyped")
  uses.each do |at,name|
    call=one[file["calls"].select{|c|c.dig("start","line")==at && c["method_name"]==name}]
    node=body.breadth_first_search{|n|Prism::CallNode===n && n.location.start_line==at && n.name.to_s==name}
    raise unless node.receiver.nil? && one[node.arguments.arguments].slice==ivar && node.location.start_column==call.dig("start","column")
    raise unless call["method_decls"]==[owner+"#"+name] && call["arguments"]==[{"node"=>"ivar","type"=>"untyped"}]
    deps=premises+["stable_dispatch","no_intervening_write:"+ivar]
    lost=hold & deps
    edges<<{path:,digest:,owner:,action:,writer:,line:,producer:,ivar:,at:,name:,type:,deps:,lost:,routes:routes.size}
    call["arguments"].first["type"]=type if lost.empty?
  end
end
File.write(out,JSON.generate(doc))
File.write(out+".edges",JSON.generate({edges:,inputs:[sha[facts],sha[report]],verified:false,rename:false}))
