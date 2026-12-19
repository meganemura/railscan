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
    if Prism::CallNode===n && n.name==:generate! && Prism::CallNode===n.receiver && n.receiver.name==:api_tokens
      args=n.arguments.arguments
      raise unless args.one? && Prism::KeywordHashNode===args.first && args.first.elements.one?
      pair=args.first.elements.first
      raise unless pair.key.unescaped=="name"
      if file.start_with?("app/")
        raise unless n.receiver.receiver.slice=="@user" && pair.value.slice=="api_token_name"
      else
        raise unless Prism::StringNode===pair.value
      end
      edges<<[file,n.location.start_line,pair.value.type]
    end
    false
  end
end
raise unless edges.size==3 && edges.count{|f,*|f.start_with?("test/")}==2
raise unless File.read(base+"/users/api_tokens_controller.rbs").match?(/def api_token_name: .* -> ::String$/)
src=File.read(base+"/api_token.rbs")
keys=["def self.generate!: (name: untyped)", "%a{forwards_to: ::ApiToken.generate!} def generate!: (name: untyped)"]
keys.each_with_index do |key,i|
  raise unless src.scan(key).size==i+1
  src.gsub!(key,key.sub("untyped","::String")) unless hold.intersect?(%w[all closed name association fixture])
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/api_token.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:boot,peer:"e5ee4cd4",edges:edges,held:hold,
 requires:{closed:"no other successful direct or delegated entries",name:"unchanged normal String contract",
 association:"only User branch dispatches via association; keep Array candidate unresolved if extended",
 fixture:"standard user fixtures and literals"},verified:false,rename:false}))
