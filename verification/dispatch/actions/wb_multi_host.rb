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
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && %i[disconnect normalize_scope].include?(n.name)
      owner=n.name==:disconnect ? "Oauth::Client" : n.receiver.slice
      arg=n.arguments.arguments.first
      if file.start_with?("app/")
        if n.name==:disconnect
          raise unless n.receiver.name==:find && n.receiver.receiver.name==:connected_by &&
            n.receiver.receiver.receiver.slice==owner && arg.slice=="@user"
        else
          raise unless arg.slice=="params[:scope]"
        end
      end
      edges<<[file,n.location.start_line,n.name,owner,arg.type]
    end
    false
  end
end
raise unless edges.map{|e|e[2]}.tally=={disconnect:2,normalize_scope:6}
hosts=%w[access_token authorization_code device_grant refresh_token]
rules={"client"=>["def disconnect: (untyped user)","::User",%w[callback member]],"scoped/class_methods"=>["def normalize_scope: (untyped requested)","::request_value",%w[params concern]]}
hosts.each do |host|
  rules[host]=["%a{forwards_to: ::Oauth::Scoped::ClassMethods#normalize_scope} def normalize_scope: (untyped requested)","::request_value",%w[params concern]]
end
raise unless File.read(base+"/user_scoped.rbs").include?("} -> ::User")
FileUtils.cp_r(base,out)
rules.each do |name,(key,type,deps)|
  path=out+"/oauth/"+name+".rbs"
  src=File.read(path)
  raise name unless src.scan(key).size==(hosts.include?(name) ? 2 : 1)
  next if hold.intersect?(deps+%w[all lookup tests])
  src.gsub!(key,key.sub("untyped",type))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,rules:rules,held:hold,
 requires:{lookup:"closed calls, standard owner lookup",tests:"fixture user and request-domain inputs",
 callback:"set_user normal return dominates action and no ivar replacement",
 member:"scalar member path and single record finder",params:"standard request parser",
 concern:"four hosts share class methods and annotations preserve input"},
 verified:false,rename:false}))
