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
rules={
 account:["account","allows_outside_app_client_id?",%w[current]],
 verify:["oauth/client","self.verified_client_id?",%w[current tests account_body]],
 resolve:["oauth/client/metadata_document/class_methods","resolve",%w[tests concern]],
 url:["oauth/client_metadata_document","self.url?",%w[tests concern resolve_body]],
 find:["oauth/client","self.find_by_client_id",%w[tests concern resolve_body]]}
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && (id=rules.keys.find{|k|rules[k][1].delete_prefix("self.")==n.name.to_s})
      recv=n.receiver&.slice
      if id==:resolve && recv!="Oauth::Client"
        raise unless file=="app/models/embed_provider.rb" && !recv && n.location.start_line==150
        next false
      end
      arg=n.arguments&.arguments&.first
      source=if file.start_with?("test/")
        :test
      elsif arg&.slice=="params[:client_id]"
        :request
      elsif arg&.slice=="client_id"
        id==:verify ? :account : :resolve
      else
        raise [file,n.location.start_line,id].inspect
      end
      edges << [file,n.location.start_line,n.location.start_column,id,source,arg&.type]
    end
    false
  end
end
p edges.map{|e|e.values_at(3,4)}.tally
raise unless edges.size==36
FileUtils.cp_r(base,out)
applied=[]
rules.each do |id,(path,name,deps)|
  next if hold.intersect?(deps+%w[all request dispatch])
  target=File.join(out,path+".rbs")
  src=File.read(target)
  key="def #{name}: (untyped client_id)"
  raise unless src.scan(key).one?
  src.sub!(key,key.sub("untyped","::request_value"))
  RBS::Parser.parse_signature(src)
  File.write(target,src)
  applied<<id
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,rules:rules,held:hold,applied:applied,
  requires:{request:"standard params and recursive request_value alias unchanged",
    dispatch:"only pinned entries, no dynamic sends or overrides; implicit EmbedProvider.resolve uses unrelated self",
    current:"account via Current",tests:"test constants, fixtures and parsed fields within request_value",
    concern:"Client singleton includes metadata ClassMethods, implicit finder on Client",
    account_body:"account forwards the unchanged input",resolve_body:"resolve forwards the unchanged input"},
  verified:false,rename:false}))
