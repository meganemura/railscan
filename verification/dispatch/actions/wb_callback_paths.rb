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
prior=JSON.parse(File.read(base+".json"))
raise unless prior["boot"]==boot && (prior["hold"] - %w[callback scalar_id]).empty?
prior.fetch("manifest").each{|f,h|raise f unless Digest::SHA256.file(root+"/"+f).hexdigest==h}
facts=JSON.parse(File.read(full+"/facts.json"))
names=%w[set_book set_leaf set_leafable]
edges=[]
unmatched=[]
owners=facts.fetch("controllers").select{|c|c["callbacks"].any?{|cb|cb["method"]=="set_leafable"}}
raise unless owners.map{|c|c["name"]}.sort==prior.fetch("entries").keys.sort
owners.each do |c|
  owner=c.fetch("name")
  entry=prior["entries"].fetch(owner)
  variable=entry.last
  raise if %w[book leaf].include?(variable)
  callbacks=c["callbacks"].select{|cb|names.include?(cb["method"])}
  raise unless callbacks.map{|cb|cb["method"]}==names
  facts["routes"].select{|r|r["controller"]==owner}.each do |route|
    action=route["action"]
    next unmatched << route unless c["actions"].include?(action)
    raise unless route["reason"].nil? && entry.include?(route["line"])
    run=callbacks.select do |cb|
      raise if cb["conditional"]
      (!cb["only"] || cb["only"].include?(action)) && !cb["except"].include?(action)
    end.map{|cb|cb["method"]}
    raise unless run==(%w[new create].include?(action) ? ["set_book"] : names)
    edges << {owner:,action:,route:,run:,write:run.size==3 ? "@"+variable : nil}
  end
end
raise unless edges.size==22 && edges.count{|e|e[:write]}==16 && unmatched.size==3
hold=ENV.fetch("HOLD","").split(",")
hold << "callback" if prior["hold"].include?("callback")
hold << "id" if prior["hold"].include?("scalar_id")
deps={
  "controller_leafable_name"=>%w[inflector],
  "instance_name"=>%w[inflector],
  "set_book"=>%w[callback book_id],
  "set_leaf"=>%w[callback book_id id],
  "set_leafable"=>%w[callback book_id id delegated],
  "book"=>%w[callback book_id noncollision html],
  "leaf"=>%w[callback book_id id noncollision html]}
live=deps.select{|_,needs|(needs & hold).empty?}.keys
results={"controller_leafable_name"=>"::String","instance_name"=>"::String",
  "set_book"=>"::Book","set_leaf"=>"::Leaf","set_leafable"=>"(::Page | ::Section | ::Picture)?"}
concern=File.read(base+"/set_book_leaf.rbs")
results.each do |name,type|
  next unless live.include?(name)
  line=concern.lines.grep(/^  private def #{name}: /)
  raise unless line.one? && line.first.end_with?(" -> untyped\n")
  concern.sub!(line.first,line.first.sub(/untyped$/,type))
end
helper=File.read(base+"/pages_helper.rbs")
line=helper.lines.grep(/^  def page_title: /)
raise unless line.one? && line.first.include?("(untyped leaf, untyped book)")
sig=line.first.dup
%w[leaf book].each{|n|sig.sub!("untyped #{n}","::#{n.capitalize} #{n}") if live.include?(n)}
helper.sub!(line.first,sig)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
{"set_book_leaf"=>concern,"pages_helper"=>helper}.each do |file,data|
  RBS::Parser.parse_signature(data)
  File.write(out+"/"+file+".rbs",data)
end
File.write(out+".json",JSON.pretty_generate({boot:,prior:Digest::SHA256.file(base+".json").hexdigest,
  edges:,unmatched:,deps:,live:,hold:,verified:false,rename:false,
  assumptions:["fixed REST and slug paths with scalar identifiers, no direct or alternate invocation",
    "standard inflections, callback order, no intervening writes, ordinary HTML show only for title",
    "closed delegated types in storage or absent association; setter returns assigned value",
    "no view overrides or alternate page_title calls; same token in demo model outside helper context"],
  unresolved:["model_class has no demonstrated caller"]}))
p live
