require "json"
require "digest"
require "rbs"
require "prism"
root,w2,out=ARGV
sha=->(p){Digest::SHA256.file(p).hexdigest}
raise unless sha[w2]=="25d65df20c1fe92a3442f4d78ba68ecd820655ae26e4c0eb7bd0a815ac9ddd8a"
require File.expand_path(w2)
path="app/controllers/signup_controller.rb"
src=File.join(root,path)
raise unless sha[src]=="7b4c30288c8c67f2ac9d7b128e8f6b62a623fa37e6ab99d1bc0448bad4ce9fb1"
report=File.join(root,"base.json")
file=JSON.parse(File.read(report))["files"].find{|f|f["path"]==path}
raise unless file["status"]=="typed" && file["unchecked"]==[]
one=->(xs){raise unless xs.one?;xs.first}
call=->(at,name){one[file["calls"].select{|c|c["method_name"]==name && c["start"]["line"]==at}]}
method=Prism.parse_file(src).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:invited}
exits=[]
method.breadth_first_search do |n|
  if Prism::ReturnNode===n
    node=one[n.arguments.arguments]
    raise unless node.name==:redirect_to && !node.receiver && Prism::StringNode===one[node.arguments.arguments]
    row=call[node.location.start_line,"redirect_to"]
    raise unless row["start"]["column"]==node.location.start_column
    raise unless Sigfactory::NormalExit.exact?(row,"::SignupController","redirect_to","::Integer")
    raise if Sigfactory::NormalExit.exact?(row.merge("method_decls"=>["::Other#redirect_to"]),"::SignupController","redirect_to","::Integer")
    exits<<row["start"]
  end
  false
end
raise unless exits.size==2
first=call[31,"first"]
raise unless first["method_decls"]==["::Invitation::ActiveRecord_Relation#first"] && first["return_type"]=="(::Invitation | nil)"
model=File.join(root,"sig/sigfactory/invitation.rbs")
controller=File.join(root,"sig/sigfactory/signup_controller.rbs")
raise unless File.read(model).include?("def email: () -> ::String?") && File.read(controller).include?("@invitation: ::Invitation | nil")
raise unless call[42,"email="]["method_decls"]==["::User#email="]
deps=%w[w2_redirect_contract exact_dispatch invitation_domain normal_nil_missing reader_string_optional ordinary_assignment]
lost=deps & ENV["HOLD"].to_s.split(",")
rbs=File.read(controller)
raise unless rbs.include?("def invited: () ?{ (?) -> untyped } -> untyped")
rbs.sub!("def invited: () ?{ (?) -> untyped } -> untyped","def invited: () ?{ (?) -> untyped } -> (::Integer | ::String | nil)") if lost.empty?
RBS::Parser.parse_signature(rbs)
File.write(out,rbs)
proof={inputs:[src,w2,report,model,controller].to_h{|p|[p,sha[p]]},exits:,deps:,lost:,assignment:"RHS on success",exception:"nil.email",normal_skip:"nil",verified:false,rename:false}
File.write(out+".json",JSON.generate(proof))
p [exits,lost]
