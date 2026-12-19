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
hold |= %w[callback challenge] unless ENV["TRY_CREATE"]=="1"
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && (%i[find_by_raw_code redeem! verify_presentation!].include?(n.name) ||
       (n.name==:generate! && n.receiver&.slice=="Oauth::AuthorizationCode"))
      kind=(n.name==:redeem! && n.receiver&.slice=="grant") ? :other : :code
      edges<<[file,n.location.start_line,n.name,kind,(n.arguments&.arguments || []).map(&:type)]
    end
    false
  end
end
p edges.group_by{|e|e[2]}.transform_values(&:size)
raise unless edges.select{|e|e[3]==:other}.map{|e|e[1]}==[69]
rules=[
 ["self.find_by_raw_code","untyped raw_code","::request_value raw_code",%w[lookup]],
 ["self.generate!","redirect_uri: untyped","redirect_uri: ::request_value",%w[callback]],
 ["self.generate!","code_challenge: untyped","code_challenge: ::request_value",%w[challenge]]]
%w[redeem! verify_presentation!].each do |name|
  %w[redirect_uri code_verifier].each do |arg|
    rules<<[name,"#{arg}: untyped","#{arg}: ::request_value",["receiver",arg]+(name=="redeem!" ? [] : ["forward"])]
  end
end
FileUtils.cp_r(base,out)
rules.each do |name,old,new_type,deps|
  next if hold.intersect?(deps+%w[all request tests])
  path=out+"/oauth/authorization_code"+(name.start_with?("self.") ? "" : "/redemption")+".rbs"
  src=File.read(path)
  rows=src.lines.select{|l|l.include?("def #{name}:") && l.include?(old)}
  raise name unless rows.one?
  src.sub!(rows.first){rows.first.sub(old,new_type)}
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,rules:rules,held:hold,
 requires:{request:"ordinary parser and closed inputs",tests:"test fields and fixtures within request_value",
 callback:"unchanged callback assignment",receiver:"finder normal return after nil exit, separate grant owner",
 forward:"unchanged forwarding to private verifier",lookup:"standard class lookup",challenge:"direct request field"},
 verified:false,rename:false}))
