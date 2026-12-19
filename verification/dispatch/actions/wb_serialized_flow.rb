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
hold |= ["all"] unless ENV["TRY_DOCUMENT"]=="1"
file="app/models/embed_provider.rb"
tree=Prism.parse_file(File.join(root,file))
raise unless tree.success?
edges=[]
tree.value.breadth_first_search do |n|
  if Prism::CallNode===n && %i[resolve build normalize_config].include?(n.name)
    raise if n.receiver
    edges<<[n.location.start_line,n.name.to_s,n.arguments.arguments.first.type]
  end
  false
end
raise unless edges.sort.map{|e|e.take(2)}==[[150,"resolve"],[157,"build"],[171,"normalize_config"]]
raise unless File.read(root+"/app/models/account.rb").include?("serialize :embed_providers, coder: JSON")
rules={
 "resolve"=>["source","[::String?, ::document_value]",%w[env tuple]],
 "build"=>["entries","::document_value",%w[env parse]],
 "normalize_config"=>["entry","::document_value",%w[env parse coerce]]}
rules["resolve"][1]="::Array[::document_value]" if ENV["EXPERIMENT_ARRAY"]=="1"
src=File.read(base+"/embed_provider.rbs")
raise unless src.include?("-> (::Array[::document_value] | nil)")
rules.each do |name,(arg,type,deps)|
  next if hold.intersect?(deps+%w[all decoded closed])
  key="def self.#{name}: (untyped #{arg})"
  raise unless src.scan(key).one?
  src.sub!(key,key.sub("untyped",type))
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/embed_provider.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,rules:rules,held:hold,
 requires:{closed:"only these private entries, standard lookup, no mutation during evaluation",
 decoded:"fresh database read with standard JSON coder, no dirty objects or extended conversions",
 env:"standard environment presence String or nil",tuple:"two positional components",
 parse:"standard JSON fallback or array of documents",coerce:"Kernel.Array on Hash yields key-value arrays also in document_value"},
 verified:false,rename:false}))
