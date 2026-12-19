require "rbs"
require "prism"
require "digest"
require "json"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
facts=File.read(full+"/facts.json")
raise unless Digest::SHA256.hexdigest(facts)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
edges=[]
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
files=JSON.parse(facts).dig("inputs","files").dup
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
paths.each{|p|files[p] ||= Digest::SHA256.file(File.join(root,p)).hexdigest}
files.each do |p,h|
  next unless p.end_with?(".rb") && p!="config/sigfactory.rb"
  path=File.join(root,p)
  raise p unless Digest::SHA256.file(path).hexdigest==h
  t=Prism.parse_file(path)
  raise unless t.success?
  t.value.breadth_first_search do |n|
    if Prism::CallNode===n && %i[update_access update_with_access].include?(n.name)
      edges<<[p,n.location.start_line,n.name.to_s]
    end
    false
  end
end
raise unless edges.select{|e|e.last=="update_access"}.map{|e|e[1]}.sort==[6,12,19,22,30,33,51,77,106]
raise unless edges.select{|e|e.last=="update_with_access"}.map{|e|e[1]}==[60]
hold=ENV.fetch("HOLD","").split(",")
req={readers:%w[closed array integer_or_nil guard no_rebind no_mutation pluck],attributes:%w[closed params assignable]}
raise unless (hold-req.values.flatten).empty?
src=File.read(base+"/book/accessable.rbs")
book=File.read(base+"/book.rbs")
if (hold & req[:readers]).empty?
  raise unless src.sub!("readers: untyped","readers: ::Array[::Integer?]")
end
if (hold & req[:attributes]).empty?
  raise unless src.sub!("untyped attributes","::ActionController::Parameters attributes")
  lines=book.lines
  raise unless lines[395].include?("def update:") && lines[397].strip=="| (::Hash[::String, untyped] attributes) -> bool"
  lines.insert(398,"            | (::ActionController::Parameters attributes) -> bool?\n")
  book=lines.join
end
FileUtils.mkdir_p(out+"/book")
{"book/accessable"=>src,"book"=>book}.each do |stem,text|
  RBS::Parser.parse_signature(text)
  File.write(out+"/"+stem+".rbs",text)
end
File.write(out+".json",JSON.pretty_generate({edges:edges,requires:req,held:hold,
 proof:"nil disparity exits; successful update and truthy first imply second nonnil under standard nil? and stable locals; permitted assignable Parameters update normally returns bool or nil; closed ordinary app and test calls",
 verified:false,rename:false}))
p edges.map{|p,l,n|[p,l]}
