require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
file="oauth/mcp_server"
pins={"config/application.rb"=>"cb75610b42ef8e1a0b1b49b7d455f6f5ed0d89e63dcb397596c9d2148f094ca5",
 "app/models/#{file}.rb"=>"07719da62b0ac9f7c509fd441cfc3942c20bc3d2982829923008e1953e0d5b49"}
pins.each do |path,d|
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
end
sig=File.read(base+"/"+file+".rbs")
raise unless sig.include?("module ::Oauth::McpServer\n  extend ::Oauth::McpServer\n")
deps=pins.values+["config/application.rb:33 ENV[] => String?","presence preserves String?",
  "Rails.configuration.x.mcp_server.secret unchanged","extend self via generated signature only; no host ledger",
  "length guard returns original value or nil"]
plans={"secret"=>[[file],"::String?",deps]}
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(files,type,_)|
  files.each do |file|
    path=out+"/"+file+".rbs"
    text=File.read(path)
    defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      .select { _1.kind==:instance && _1.name.to_s==name }
    raise name unless defs.one? && defs.first.overloads.one?
    loc=defs.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    text[loc.start_pos...loc.end_pos]=type
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,
 assumes:["ordinary Rails and core methods, closed host set, stable dispatch, normal exits only"]}))
p changes.keys
