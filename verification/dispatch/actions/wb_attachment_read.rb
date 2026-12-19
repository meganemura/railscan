require "set"
require "json"
require "prism"
require "digest"
require "rbs"
root,full,base,impl,out=ARGV
sha=Digest::SHA256.file(impl).hexdigest
raise unless sha=="c0e561045af3d6c83d2d21636395480735bc5da508ae1ef0ac24fb7fd1a8f6fc"
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
facts=JSON.parse(File.read(full+"/facts.json"))
hold=ENV.fetch("HOLD","").split(",")
Dir.mkdir(out)
rows=[]
facts["models"].each do |m|
  file=m["path"]
  next unless file && file.start_with?("app/models/") && File.file?(root+"/"+file)
  src=File.binread(root+"/"+file)
  raise file unless Digest::SHA256.hexdigest(src)==facts["inputs"]["files"].fetch(file)
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.breadth_first_search do |node|
    next false unless Prism::CallNode===node && !node.receiver && node.name==:has_one_attached
    arg=node.arguments.arguments.first
    raise unless Prism::SymbolNode===arg
    name=arg.unescaped
    owner=m.fetch("name")
    next false unless m["associations"].map{|a|a["name"]}.to_set.superset?(["#{name}_attachment","#{name}_blob"].to_set)
    raise unless m.fetch("generated_methods").any?{|r|r["singleton"] && r["name"]=="with_attached_#{name}"}
    deps=["#{owner}.#{name}.lookup","#{owner}.#{name}.cache","standard_proxy"]
    type=hold.intersect?(deps) ? "untyped" : "::ActiveStorage::Attached::One"
    rows<<{owner:,name:,type:,deps:,file:,offset:node.location.start_offset}
    false
  end
end
raise unless rows.map{|r|r[:owner]}.sort==%w[Book Picture]
rows.each do |r|
  path="/"+r[:owner].downcase+".rbs"
  s=File.read(base+path)
  head="  def #{r[:name]}: () -> "
  raise unless s.sub!(head+"untyped",head+r[:type])
  RBS::Parser.parse_signature(s)
  File.write(out+path,s)
end
File.write(out+".json",JSON.pretty_generate({rows:,sha:,boot:,verified:false,rename:false,
  assumptions:"ordinary generated dispatch, fresh or correctly populated cache, no override; normal reads only",
  unknown:"attachment existence and blob presence remain open"}))
