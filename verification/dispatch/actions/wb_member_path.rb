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
routes=JSON.parse(File.read(full+"/facts.json")).fetch("routes").select do |r|
  r["controller"]=="::Sessions::TransfersController" && r["action"]=="update"
end
raise unless routes.size==2 && routes.all?{|r|r.values_at("path","line","reason")==["config/routes.rb",8,nil]}
sites=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:find_by_transfer_id
      raise unless n.receiver.name==:active && n.receiver.receiver.slice=="User"
      arg=n.arguments.arguments.fetch(0)
      raise unless arg.name==:[] && arg.receiver.name==:params && arg.arguments.arguments.first.unescaped=="id"
      sites<<[file,n.location.start_line]
    end
    false
  end
end
raise unless sites==[["app/controllers/sessions/transfers_controller.rb",8]]
FileUtils.cp_r(base,out)
deps=%w[all routes params lookup relation]
["user","user/transferable/class_methods"].each_with_index do |path,i|
  target=out+"/"+path+".rbs"
  src=File.read(target)
  key="def find_by_transfer_id: (untyped id)"
  if i==0
    key="%a{forwards_to: ::User::Transferable::ClassMethods#find_by_transfer_id} "+key
    raise unless src.include?("def self.active: (*untyped, **untyped) -> ::User::ActiveRecord_Relation")
  end
  raise unless src.scan(key).size==[2,1][i]
  next if hold.intersect?(deps)
  src.gsub!(key,key.sub("untyped id","::String id"))
  RBS::Parser.parse_signature(src)
  File.write(target,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,peer:"e8d53d18",sites:sites,routes:routes,held:hold,
 requires:{routes:"only ordinary member routes with required path segment",params:"standard string segment and no rewriting",
 lookup:"closed calls, no other direct or proxy entries",relation:"active returns annotated relation and preserves argument"},
 verified:false,rename:false}))
