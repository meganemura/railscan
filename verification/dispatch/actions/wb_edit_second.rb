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
peer="tmp/peer1639.tsv"
raise unless Digest::SHA256.file(peer).hexdigest=="9ff807d1648aedc625bda663eebb44b2151c555dfcfdddc0bcb1f8a628026607"
row=File.readlines(peer,chomp:true).map { |l| l.split("\t") }.find { |r| r[4]=="B33d4e9b42388" }
raise unless other=="("+row.fetch(6)+")" && row[2]==branches.first
raise unless src.lines.any? { |l| l.include?("def #{branches.last}: (untyped leaf_params, #{other} leafable_params)") }
FileUtils.cp_r(base,out)
if hold.empty?
  raise unless src.sub!("def #{branches.first}: (untyped leaf_params, untyped leafable_params)",
    "def #{branches.first}: (untyped leaf_params, #{other} leafable_params)")
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+edit+".rbs",src)
end
File.write(out+".json",JSON.pretty_generate(boot:boot,edges:edges,input:input,peer:row,held:hold,
  requires:["closed private edges, no argument replacement or destructive effects in guard",
    "ordinary edit keyword defaults and closed inputs"],verified:false,rename:false))
