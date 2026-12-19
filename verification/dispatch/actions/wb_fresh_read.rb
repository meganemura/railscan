require_relative "wb_history_paths"
require "prism"
root,prior,out=ARGV
model="app/models/oauth/refresh_token.rb"
mod="app/models/oauth/refresh_token/rotation.rb"
pins={model=>"57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88",
      mod=>"d8ed546800a5baf5c32cbaca3cb38c2d71d819384476336affe0bba148a84f70"}
pins.each{|f,h|raise unless Digest::SHA256.file(File.join(root,f)).hexdigest==h}
calls=IO.popen(["git","-C",root,"grep","-n","rotate_to?","--","*.rb"], &:read).lines
raise unless $?.success? && calls.map{|l|l.split(":",3).take(2)}==[[mod,"34"],[mod,"52"]]
# The reviewed source binds the fresh object, passes that local to a
# private method, and reads the formal. The other read follows a restore.
ast=Prism.parse_file(File.join(root,mod)).value
find=->(kind,line){ast.breadth_first_search{|n|kind===n && n.location.start_line==line}}
binding=find.call(Prism::LocalVariableWriteNode,32)
invoke=ast.breadth_first_search{|n|Prism::CallNode===n && n.name==:rotate_to?}
formal=find.call(Prism::DefNode,52).parameters.requireds.first
read=ast.breadth_first_search{|n|Prism::CallNode===n && n.name==:raw_token && n.location.start_line==56}
raise unless binding.value.name==:generate! && binding.name==invoke.arguments.arguments.first.name
raise unless formal.name==read.receiver.name
expected=[
 [model,27,"refresh_token","::Oauth::TokenGenerator#refresh_token","::String"],
 [model,31,"raw_token=","::Oauth::RefreshToken::_Record#raw_token=","::String"],
 [mod,32,"generate!","::Oauth::RefreshToken.generate!","::Oauth::RefreshToken"],
 [mod,34,"rotate_to?","::Oauth::RefreshToken::Rotation#rotate_to?","bool"],
 [mod,56,"raw_token","::Oauth::RefreshToken::_Record#raw_token","untyped"],
 [mod,84,"raw_token","::Oauth::RefreshToken::_Record#raw_token","untyped"]]
reports=%w[s r].map do |ext|
  files=JSON.parse(File.read(File.join(prior,"mixed.#{ext}.json"))).fetch("files")
  expected.map do |file,line,name,decl,type|
    hits=files.find{|f|f["path"]==file}.fetch("calls").select{|r|r["method_name"]==name && r.dig("start","line")==line}
    raise name unless hits.one? && hits.first.values_at("kind","method_decls","return_type")==["typed",[decl],type]
    hits.first.values_at("start","end")
  end
end
raise unless reports.first==reports.last
raise unless HistoryPaths.solve[:state][:fresh]==["String"] && HistoryPaths.solve[:state][:retry].include?("unknown")
deps=%w[closed_private_entry ordinary_tap setter_identity same_receiver no_intervening_alias_write stable_lookup]
hold=ENV.fetch("HOLD","").split(",")
File.write(out,JSON.pretty_generate({pins:,expected:,positions:reports.first,requires:deps,hold:,
 fresh:hold.intersect?(deps) ? nil : "::String",restored:nil,verified:false,rename:false}))
