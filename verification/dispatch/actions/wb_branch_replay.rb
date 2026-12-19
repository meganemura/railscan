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
edit="leaf/editable"
src=File.read(base+"/"+edit+".rbs")
input=src.lines.grep(/def edit:/).fetch(0)
dict=input[/\?leaf_params: (.+)\) \?\{/,1] or raise
other=input[/\?leafable_params: (.+), \?leaf_params:/,1] or raise
branches=%w[update_and_record_edit update_without_recording_edit]
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && branches.include?(n.name.to_s)
      raise unless file=="app/models/leaf/editable.rb" && n.receiver.nil?
      raise unless n.arguments.arguments.map{|arg|arg.slice}==%w[leaf_params leafable_params]
      edges<<[file,n.location.start_line,n.name.to_s]
    end
    false
  end
end
raise unless edges.map(&:last).sort==branches
rules=[
 [edit,branches[0],"untyped leaf_params","#{dict} leaf_params",%w[hash merge]],
 [edit,branches[1],"untyped leaf_params","#{dict} leaf_params",%w[hash plain]],
 [edit,branches[0],"untyped leafable_params","#{other} leafable_params",%w[copy]],
 [edit,"dup_leafable_with_attachments","untyped leafable","(::Page | ::Picture | ::Section) leafable",%w[types]],
 ["authentication/token_lookup","find_access_token_by_header","} -> untyped","} -> ::Oauth::AccessToken?",%w[cache]],
 ["positionable","position_as_percentage","} -> untyped","} -> ::Float",%w[count]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,old,new_type,deps|
  next if hold.intersect?(deps+["all"])
  target=out+"/"+file+".rbs"
  text=File.read(target)
  rows=text.lines.select{|l|l.include?("def #{name}:") && l.include?(old)}
  raise name unless rows.one?
  text.sub!(rows.first){rows.first.sub(old,new_type)}
  RBS::Parser.parse_signature(text)
  File.write(target,text)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,held:hold,rules:rules,input:input,
 requires:{hash:"closed edit inputs, unchanged after predicate",merge:"revision branch",plain:"direct branch",
 copy:"unchanged second input after predicate",types:"loaded delegated target restricted to declared classes, non-null",
 cache:"standard relation finder and sole cache writer",count:"ungrouped sibling count, standard numeric operations"},
 verified:false,rename:false}))
