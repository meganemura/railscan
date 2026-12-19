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
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","config/routes.rb")
hold=ENV.fetch("HOLD","").split(",")
facts=JSON.parse(File.read(full+"/facts.json"))
contexts={}
sites=[]
paths.grep(/^app\/.*\.rb$/).each do |path|
  File.foreach(root+"/"+path).with_index(1){|line,i|sites << [path,i] if line.include?(".move_to_position")}
end
raise unless sites.size==2
%w[bookmarks leaves/moves manifests publications searches].each do |file|
  rel="books/#{file}_controller"
  sig=File.read(base+"/"+rel+".rbs")
  owner=sig[/^class (\S+)/,1]
  raise unless sig.include?("  include ::BookScoped\n")
  c=facts["controllers"].find{|item|item["name"]==owner}
  raise unless c["callbacks"].select{|cb|cb["method"]=="set_book"}==
    [{"method"=>"set_book","only"=>nil,"except"=>[],"conditional"=>false}]
  contexts[owner]=facts["routes"].select{|r|r["controller"]==owner}
  raise unless contexts[owner].any? && contexts[owner].all?{|r|
    (41..50).cover?(r["line"]) && !r["reason"] && c["actions"].include?(r["action"])}
end
writes={}
rows=[]
rules={
  "book_scoped"=>{set_book:["::Book",%w[parent]]},
  "books/bookmarks_controller"=>{show:["::Leaf?",%w[parent find_by]],
    last_read_leaf_id:["::String?",%w[cookie]]},
  "books/manifests_controller"=>{show:["::ActiveRecord::Relation",%w[parent scopes]]},
  "books/searches_controller"=>{create:["::ActiveRecord::Relation",%w[parent scopes]]},
  "books/leaves/moves_controller"=>{position:["::Integer",%w[to_i]],
    leaves:["::Array[::Leaf]",%w[parent array_find]],
    create:["bool?",%w[parent array_find move]]}}
rules.each do |file,methods|
  sig=File.read(base+"/"+file+".rbs")
  methods.each do |name,(type,deps)|
    row=sig.lines.grep(/^  (?:private )?def #{name}: /)
    raise unless row.one? && row.first.end_with?(" -> untyped\n")
    next unless (hold & deps).empty?
    sig.sub!(row.first,row.first.sub(/untyped$/,type))
    rows << [file,name,type]
  end
  writes[file]=sig
end
params={"offset"=>["::Integer",%w[closed to_i]],"followed_by:"=>["::Array[::Leaf]",%w[closed parent array_find]]}
sig=File.read(base+"/positionable.rbs")
line=sig.lines.grep(/^  def move_to_position: /)
raise unless line.one? && line.first.end_with?(" -> bool?\n")
updated=line.first.dup
params.each do |key,(type,deps)|
  next unless (hold & deps).empty?
  raise unless updated.sub!(key=="offset" ? "untyped offset" : "followed_by: untyped",
    key=="offset" ? type+" offset" : "followed_by: "+type)
  rows << ["positionable",key,type]
end
writes["positionable"]=sig.sub(line.first,updated)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
writes.each{|file,data|RBS::Parser.parse_signature(data);File.write(out+"/"+file+".rbs",data)}
File.write(out+".json",JSON.pretty_generate({boot:,contexts:,sites:,rules:,params:,rows:,hold:,verified:false,rename:false,
  assumptions:["ordinary nested scalar book_id, callback dominates access, stable associations",
  "ordinary incoming cookies without prior same-request assignment; to_i on standard inputs",
  "array find normal results are arrays of records; no order, cardinality or existence guarantee",
  "empty destructuring raises on nil receiver, otherwise stable move contract",
  "closed application callers for positionable arguments; optional rest defaults to empty array",
  "scope chains preserve relation, no claim of exact relation subclass"]}))
p rows.size
