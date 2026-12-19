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
owners={"ApiToken"=>"api_token","Oauth::AccessToken"=>"oauth/access_token","Oauth::RefreshToken"=>"oauth/refresh_token"}
names=%w[find_by_raw_token find_active_by_raw_token find_presented! exchange_for_mcp_server!]
edges=[]
deps=Hash.new { |h,k| h[k]=%w[request lookup] }
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  visit=lambda do |n,scope|
    scope=n.name.to_s if Prism::DefNode===n
    if Prism::CallNode===n && names.include?(n.name.to_s)
      recv=n.receiver&.slice
      kind=:constant
      if recv.nil?
        recv=owners.key(file.delete_prefix("app/models/").delete_suffix(".rb"))
        kind=:implicit
      elsif recv=="Oauth::AccessToken.unbound"
        kind=:relation
        recv=recv.delete_suffix(".unbound")
      end
      raise [file,n.location.start_line].inspect unless owners.key?(recv)
      key=[recv,n.name.to_s]
      arg=n.arguments.arguments.first
      source=if file.start_with?("test/")
        "tests/"+recv
      elsif kind==:implicit
        raise unless names.include?(scope) && %w[raw_token raw_subject_token].include?(arg.slice)
        [recv,scope]
      elsif arg.slice=="bearer_token"
        "header"
      elsif arg.slice.start_with?("params[")
        "request"
      else
        raise file
      end
      deps[key] |= [source]
      deps[key] |= ["relation"] if kind==:relation
      edges << [file,n.location.start_line,n.location.start_column,kind,key,source,arg.type]
    end
    n.compact_child_nodes.each{|child|visit.call(child,scope)}
  end
  visit.call(tree.value,nil)
end
p edges.group_by{|e|e[3]}.transform_values(&:size)
raise unless deps.size==6
loop do
  prior=deps.transform_values(&:dup)
  prior.each{|k,v|v.grep(Array).each{|parent|deps[k]|=prior.fetch(parent)}}
  break if deps==prior
end
FileUtils.cp_r(base,out)
edited=[]
deps.each do |(owner,name),conditions|
  next if hold.intersect?(conditions+["all",owner])
  file=File.join(out,owners.fetch(owner)+".rbs")
  src=File.read(file)
  keys=["def self.#{name}: (untyped raw_", "%a{forwards_to: ::#{owner}.#{name}} def #{name}: (untyped raw_"]
  keys.each_with_index do |key,i|
    next if i==1 && hold.include?("proxies")
    count=src.scan(key).size
    raise [key,count].inspect unless count==(i==0 ? 1 : 2)
    src.gsub!(key,key.sub("untyped","::request_value"))
  end
  RBS::Parser.parse_signature(src)
  File.write(file,src)
  edited<<[owner,name]
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,requires:deps.to_a,edited:edited,held:hold,
 assumptions:["closed lookup and ordinary constants; no unseen entries","request parser matches recursive request_value",
 "test inputs within request_value per owner","header String or nil","unbound relation dispatches to class",
 "implicit calls preserve argument and class self","proxy annotations preserve positional input"],
 verified:false,rename:false}))
