# Frozen action replay. Never change the global Parameters#[] signature:
# other code can construct Parameters containing arbitrary Ruby values.
require "digest"
require "json"
require "rbs"
root,report,out=ARGV
path="app/controllers/messages_controller.rb"
pin=Digest::SHA256.file("#{root}/#{path}").hexdigest
raise unless pin=="0177eef0abefa6f61a6e6f314484ff3e6ac4da4a2b5e70b34d88c9fdec2d7a83"
calls=JSON.parse(File.read(report))["files"].find{|f|f["path"]==path}.fetch("calls")
mime="ActionController::MimeResponds"
edges=[[11,"#{mime}#respond_to"],[12,"#{mime}::Collector#html"],[24,"#{mime}::Collector#json"],
       [21,"Message#recipient_username="],[25,"ActionController::Instrumentation#render"]]
[19,21].each do |line|
  edges << [line,"ActionController::StrongParameters#params"] << [line,"ActionController::Parameters#[]"]
end
proof=edges.map do |line,decl|
  rows=calls.select{|c|c.dig("start","line")==line && c["method_name"]==decl.split("#").last}
  raise decl unless rows.one? && rows.first["kind"]=="typed" && rows.first["method_decls"]==["::#{decl}"]
  c=rows.first
  raise if line==25 && c["return_type"]!="::String"
  raise if [12,24].include?(line) && c["return_type"]=="untyped"
  c
end
deps=%w[route_only standard_request no_custom_values normal_negotiation standard_render stable_lookup no_nonlocal_exits]
hold=ENV.fetch("HOLD","")
file="sig/sigfactory/messages_controller.rbs"
sig=File.read("#{root}/#{file}")
from="def index: () ?{ (?) -> untyped } -> untyped"
raise unless sig.scan(from).one?
active=!deps.include?(hold)
if active
  sig=sig.sub(from,from.delete_suffix("untyped")+"::MessagesController::request_value")
  sig+="\nclass ::ActionDispatch::Http::UploadedFile\nend\n"
  sig+="type ::MessagesController::request_value = nil | bool | ::String | ::Float | ::Integer | ::ActionDispatch::Http::UploadedFile | ::ActionController::Parameters | ::Array[::MessagesController::request_value]\n"
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/index-proof.json",JSON.pretty_generate({active:,hold:,path:,pin:,proof:,deps:,verified:false,html:["nil","assigned_rhs"],json:"String"}))
