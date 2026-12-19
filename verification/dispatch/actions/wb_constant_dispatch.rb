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
ns=JSON.parse(File.read(full+"/facts.json")).fetch("namespaces").to_h{|v|[v.fetch("name"),v]}
hosts=ns.values.select{|v|(v["includes"]+v["prepends"]).include?("SetBookLeaf")}.map{|v|v["name"]}
loop do
  before=hosts.size
  hosts|=ns.values.select{|v|hosts.include?(v["superclass"]) || !(hosts & (v["includes"]+v["prepends"])).empty?}.map{|v|v["name"]}
  break if hosts.size==before
end
raise unless hosts.sort==%w[LeafablesController PagesController PicturesController SectionsController]
edges=hosts.sort.map do |host|
  # Only these four regular English plurals, conditional on the configured inflector.
  target=host.delete_suffix("Controller").delete_suffix("s")
  [host,ns.fetch(host)["superclass"],target,ns.fetch(target)["kind"]]
end
path="app/controllers/concerns/set_book_leaf.rb"
tree=Prism.parse_file(File.join(root,path))
raise unless tree.success?
calls=[]
tree.value.breadth_first_search do |n|
  calls<<[n.location.start_line,n.name] if Prism::CallNode===n && %i[constantize singularize demodulize remove].include?(n.name)
  false
end
raise unless calls.map(&:last).sort==%i[constantize demodulize remove singularize]
result=edges.map{|_,_,name,_|"singleton(::#{name})"}.join(" | ")
FileUtils.cp_r(base,out)
target=out+"/set_book_leaf.rbs"
src=File.read(target)
deps=%w[all closure lookup inflections constants]+hosts+edges.map{|e|e[2]}
if hold.intersection(deps).empty?
  row=src.lines.find{|l|l.include?("def model_class:") && l.end_with?("} -> untyped\n")} or raise
  src.sub!(row,row.sub("} -> untyped","} -> ("+result+")"))
end
RBS::Parser.parse_signature(src)
File.write(target,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,sites:calls,path:path,result:result,deps:deps,held:hold,
 requires:{closure:"all possible self classes represented including base; no other inclusion, extension or subclass",
 lookup:"ordinary name, remove and constantize, unchanged controller helper",
 inflections:"regular singulars for pinned host names",constants:"stable top-level names and kinds across autoload epoch"},
 observed_callers:false,verified:false,rename:false}))
