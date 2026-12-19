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
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && ((%i[audience_for authenticates?].include?(n.name) && n.receiver&.slice=="Oauth::McpServer") ||
      (n.name==:canonical && file=="app/models/oauth/mcp_server.rb"))
      arg=n.arguments.arguments.fetch(0)
      source=case arg
      when Prism::StringNode then :literal
      when Prism::LocalVariableReadNode then :local
      when Prism::CallNode
        raise unless arg.name==:[]
        arg.receiver.name
      else raise arg.type.to_s
      end
      edges<<[file,n.location.start_line,n.name,source]
    end
    false
  end
end
p edges.map{|e|e.drop(2)}.tally
raise unless edges.size==5
rules={
 canonical:["url","::String",%w[env snapshot guard]],
 audience_for:["resource","::request_value",%w[params fixture]],
 authenticates?:["client_secret","::raw_form_value",%w[parser]]}
src=File.read(base+"/oauth/mcp_server.rbs")
rules.each do |name,(arg,type,deps)|
  next if hold.intersect?(deps+%w[all closed])
  key="def #{name}: (untyped #{arg})"
  raise unless src.sub!(key,key.sub("untyped",type))
  if name==:authenticates?
    src << "\ntype raw_form_value = ::String | ::Integer | ::Float | bool | nil | ::ActionDispatch::Http::UploadedFile | ::Array[::raw_form_value] | ::Hash[::String | ::Symbol, ::raw_form_value]\n"
  end
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/oauth/mcp_server.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:boot,peer:"d4363b40",edges:edges,rules:rules,held:hold,
 requires:{closed:"ordinary dispatch and no unlisted calls",env:"standard ENV presence String or nil",
 snapshot:"setup preserves configuration and restores both slots without mutation",guard:"truthy local from same read",
 params:"standard wrapped controller values",fixture:"literal test entry",parser:"standard raw request hash, no custom parser or external writes"},
 verified:false,rename:false}))
