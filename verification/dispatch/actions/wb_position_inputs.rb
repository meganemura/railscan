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
facts=JSON.parse(File.read(full+"/facts.json"))
leaf=facts.fetch("models").find{|m|m["name"]=="Leaf"}
score=leaf.fetch("attributes").find{|a| a["name"]=="position_score"}
raise unless score && score["reads"]=="::Float" && score["null"]==false
src=File.read(root+"/app/models/concerns/positionable.rb")
tree=Prism.parse(src)
raise unless tree.success?
q=[tree.value]
calls=[]
until q.empty?
  n=q.pop
  q.concat(n.compact_child_nodes)
  next unless Prism::CallNode===n && n.name==:before_and_after_for
  raise unless !n.receiver && n.arguments.arguments.first.elements.map(&:slice)==["offset: offset","moving: all_to_move"]
  calls<<n.location.start_offset
end
raise unless calls.one?
path="/positionable.rbs"
rbs=File.read(base+path)
raise unless rbs.include?("move_to_position: (::Integer offset, ?followed_by: ::Array[::Leaf])")
rules=[
 ["offset: untyped","offset: ::Integer",%w[closure offset]],
 ["moving: untyped","moving: ::Array[::Leaf]",%w[closure host batch]],
 ["} -> ::Array[untyped]","} -> [::Integer | ::Float, ::Integer | ::Float]",%w[closure offset host batch score]],
 ["ordinal_position","::Integer",%w[host count]],
 ["position_as_percentage","::Float",%w[host count arithmetic]]]
rules.each do |from,to,deps|
  next if hold.intersect?(deps)
  if from.include?("untyped")
    raise unless rbs.sub!(from,to)
  else
    raise unless rbs.sub!(/def #{from}: .*$/){|s|s.sub("} -> untyped","} -> "+to) or raise}
  end
end
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+path,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,calls:,score:,rules:,hold:,verified:false,rename:false,
  requires:["stable single host and reviewed caller, no lock block rebinding","ungrouped count Integer, built-in float arithmetic","persisted scores Float; missing first and empty maximum raise before tuple; default gap Integer"],
  invalidate:"regenerate after callback, scope, schema, boot or caller changes; HOLD dependency"}))
