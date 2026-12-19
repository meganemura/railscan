require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"
root,base,prior,out=ARGV
raise if File.exist?(out)
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","app/models")
evidence=JSON.parse(File.read(prior+".enum.json"))
raise unless evidence["hold"].empty?
evidence.fetch("pins").each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
raw=File.read(base+"/facts.json")
raise unless Digest::SHA256.hexdigest(raw)=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
ns=JSON.parse(raw)["namespaces"].to_h{|n|[n["name"],n]}
hold=ENV.fetch("HOLD","").split(",")
rows=[]
FileUtils.cp_r(prior,out)
FileUtils.cp(prior+".json",out+".json")
%w[access account book edit leaf user/role].each do |path|
  stem=path.split("/").first
  owner=stem.capitalize
  klass=ns.fetch(owner)
  raise unless klass["prepends"].empty?
  raise if path!=stem && !klass["includes"].include?("User::Role")
  tree=Prism.parse_file(root+"/app/models/"+path+".rb")
  raise unless tree.success?
  call=tree.value.breadth_first_search{|n|Prism::CallNode===n && n.name==:enum && !n.receiver}
  key,list,options=call.arguments.arguments
  if Prism::CallNode===list
    raise unless list.name==:index_by && list.block.slice=="&:itself"
    list=list.receiver
  end
  raise unless Prism::ArrayNode===list && Prism::SymbolNode===key
  opts=options ? options.elements.to_h{|a|[a.key.unescaped,a.value.type]} : {}
  raise unless (opts.keys-%w[prefix suffix validate default]).empty?
  file=out+"/"+stem+".rbs"
  src=File.read(File.exist?(file) ? file : base+"/sig/sigfactory/"+stem+".rbs")
  list.elements.each do |v|
    raise unless Prism::StringNode===v || Prism::SymbolNode===v
    name=[(key.unescaped if opts["prefix"]==:true_node),v.unescaped,(key.unescaped if opts["suffix"]==:true_node)].compact.join("_")+"!"
    id=owner+"#"+name
    before=stem=="leaf" ? "true?" : "untyped"
    pattern="  def #{name}: () ?{ (?) -> untyped } -> "
    raise id unless src.lines.count{|l|l.chomp==pattern+before}==1
    deps=[id,owner,"enum","transaction","lookup","save!",owner+"#update!"]
    result=deps.intersect?(hold) ? "untyped" : "true?"
    src.sub!(pattern+before,pattern+result)
    rows<<{id:id,deps:deps,result:result,path:path,line:call.location.start_line}
  end
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
raise unless rows.size==18 && (hold-rows.flat_map{|r|r[:deps]}).empty?
sha=Dir.chdir(out){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
File.write(out+".family.json",JSON.pretty_generate(evidence.merge("rows"=>rows,"hold"=>hold,"sha"=>sha)))
p [sha,rows.map{|r|r[:result]}.tally]
