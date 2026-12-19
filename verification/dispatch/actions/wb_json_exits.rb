require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
sites=[]
paths.grep(/^(app|lib)\/.*\.rb$/).each do |path|
  File.foreach(root+"/"+path).with_index(1){|l,i|sites<<[path,i] if l.include?("JSON.parse(")}
end
raise unless sites.size==3
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
rows=[]
edit=lambda do |file,method,deps,from,to|
  rows<<[file,method,deps,from,to]
  next unless (hold & deps).empty?
  path=out+"/"+file+".rbs"
  sig=File.read(path)
  lines=sig.lines.grep(/^  (?:private )?def #{Regexp.escape(method)}: /)
  raise method unless lines.one? && lines.first.include?(from)
  sig.sub!(lines.first,lines.first.sub(from,to))
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
ret=->(f,m,d,t){edit.call(f,m,d," -> untyped\n"," -> "+t+"\n")}
doc="oauth/client_metadata_document"
raise unless File.read(base+"/"+doc+".rbs").include?("type document_value =")
ret.call(doc,"fetch",%w[json guard],"{ name: ::String?, redirect_uris: ::document_value }")
f="inline_script_hashes"
edit.call(f,"script_origins",%w[import],"untyped importmap","::String importmap")
ret.call(f,"script_origins",%w[import uri],"::Array[::String]")
edit.call(f,"script_hashes",%w[import],"*untyped scripts","*::String scripts")
edit.call(f,"script_hashes",%w[import],"::Array[untyped]","::Array[::String]")
f="embed_provider"
edit.call(f,"self.parse_environment",%w[env],"untyped raw","::String? raw")
edit.call(f,"self.parse_environment",%w[env json],"::Array[untyped]","::Array[::document_value]")
ret.call(f,"normalize_host",%w[standard],"::String")
ret.call(f,"self.all",%w[resolution],"::Array[::EmbedProvider]")
fields={"name"=>"::String","hosts"=>"::Array[::String]","path_prefix"=>"::String","attributes"=>"::Array[::String]?"}
ret.call(f,"self.normalize_config",%w[standard guard],"{ "+fields.map{|k,v|"#{k}: #{v}"}.join(", ")+" }?")
fields.each do |k,t|
  deps=%w[standard guard constructor]
  edit.call(f,"initialize",deps,k+": untyped",k+": "+t)
  ret.call(f,k,deps+(t.include?("Array") ? ["no_escape_write"] : []),t.delete_suffix("?"))
end
File.write(out+".json",JSON.pretty_generate({boot:,sites:,rows:,hold:,verified:false,rename:false,
 assumptions:["ordinary JSON values, unchanged metadata and name guard, redirect field unchecked",
 "standard import map JSON string, HTTP origins, normal URI joins",
 "ENV String or nil, standard coercions, nonempty filtered hosts, valid prefix",
 "only normalized constructor calls, no later writes via escaped arrays, stable resolution cache"]}))
