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
    if Prism::CallNode===n && %i[verified? valid_challenge?].include?(n.name) && n.receiver&.slice=="Oauth::Pkce"
      arg=n.arguments.arguments.first
      if n.name==:verified?
        raise unless arg.slice=="code_verifier" && file=="app/models/oauth/authorization_code/redemption.rb"
      else
        raise unless arg.name==:[] && arg.receiver.name==:params
      end
      edges<<[file,n.location.start_line,n.name,arg.type]
    end
    false
  end
end
raise unless edges.map{|e|e[2]}.sort==%i[valid_challenge? verified?]
forward=File.read(base+"/oauth/authorization_code/redemption.rbs").lines.grep(/def verify_presentation!:/)
raise unless forward.one? && forward.first.include?("code_verifier: ::request_value")
rules={"valid_challenge?"=>["code_challenge","direct"],"verified?"=>["code_verifier","forward"]}
src=File.read(base+"/oauth/pkce.rbs")
rules.each do |name,(arg,dep)|
  next if hold.intersect?(["all","closed","request",dep])
  key="def #{name}: (untyped #{arg}"
  raise unless src.sub!(key,key.sub("untyped","::request_value"))
end
FileUtils.cp_r(base,out)
RBS::Parser.parse_signature(src)
File.write(out+"/oauth/pkce.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,rules:rules,held:hold,
 requires:{closed:"standard lookup and no other successful calls",request:"wrapped parser domain",
 direct:"ordinary index lookup",forward:"unchanged forwarded argument and upstream entry proof"},
 verified:false,rename:false}))
