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
models=JSON.parse(File.read(full+"/facts.json")).fetch("models")
columns=%w[AccessToken RefreshToken].map do |name|
  row=models.find{|m|m["name"]=="Oauth::"+name}.fetch("attributes").find{|a|a["name"]=="scope"}
  raise unless row.values_at("null","reads")==[false,"::String"]
  [name,row]
end
sites=[]
refresh=[]
paths.grep(/\.rb$/).each do |path|
  tree=Prism.parse_file(File.join(root,path))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:issue_access_token!
      refresh<<[path,n.location.start_line,n.receiver.type]
    end
    if Prism::CallNode===n && n.name==:scope_without_admin
      sites<<[path,n.location.start_line,n.receiver.slice]
    end
    false
  end
end
raise unless refresh.size==10
raise unless sites==[["app/models/oauth/access_token.rb",59,"subject"]]
source=File.read(root+"/"+sites.first.first)
raise unless source.lines[49].include?("find_active_by_raw_token") && source.lines[51].include?("subject.nil?")
raise unless File.read(base+"/oauth/scoped/class_methods.rbs").match?(/def without_admin: .* -> ::String$/)
FileUtils.cp_r(base,out)
deps=%w[all closed loaded stable transform]
rules=[
 ["scoped","scope_without_admin","} -> ::String?","} -> ::String",deps],
 ["access_token","self.generate!","scope: untyped","scope: ::String",deps+%w[refresh]]]
rules.each do |stem,name,old,new_type,requires|
  next if hold.intersect?(requires)
  path=out+"/oauth/"+stem+".rbs"
  src=File.read(path)
  row=src.lines.find{|l|l.include?("def #{name}:") && l.include?(old)} or raise name
  src.sub!(row,row.sub(old,new_type))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,columns:columns,refresh:refresh,sites:sites,rules:rules,held:hold,
 requires:{closed:"only pinned call to shared reader; never generalize to arbitrary instances",
 loaded:"ordinary full-row finder, nil exits before call, no dirty initialization hooks",
 stable:"no intervening write to field, including callbacks",transform:"unchanged class helper on non-null input",
 refresh:"second entry via persisted refresh instance with same preservation"},
 verified:false,rename:false}))
