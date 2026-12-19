require "rbs"
require "fileutils"
require "open3"
require_relative "origin_index"
require_relative "check_branch_cover"
app,base,out=ARGV
def pin(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
rows=pin("#{base}/decoded.json","46c3189681e0b20623ca62996d6558c543fa12edc5eab9e6c0338ac95077bba3")
expected,read=pin("#{base}/certificate.json","17cd7a5c9f8a0195467a0c991b3dac9d3c8c0d9a7b7d61b9275cb732ae143a1b")
raise unless expected==read
row=rows.fetch(420)
owner,_,name,_=row.fetch("key")
subs={}
defs={}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  raw=File.read("#{app}/#{path}")
  tree=Prism.parse(raw)
  raise unless tree.success?
  todo=[tree.value]
  until todo.empty?
    node=todo.pop
    todo.concat(node.compact_child_nodes)
    next unless Prism::ClassNode===node && node.superclass
    subs["::"+node.constant_path.slice]="::"+node.superclass.slice
  end
  OriginIndex.index(tree.value).each do |span,(cls,side,m,d)|
    next unless m==name && side=="false"
    raise if defs.key?(cls) || d.parameters || d.body.body.size!=1
    defs[cls]=[path,span,d.body.slice]
  end
  [path,Digest::SHA256.hexdigest(raw)]
end
treehash=Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)
raise unless treehash=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"
raise unless defs.fetch(owner).last=='raise NotImplementedError.new "Implement in subclass"'
children=subs.select{|_,parent|parent==owner}.keys.sort
raise unless children.size==3 && children==defs.keys.sort-[owner] && (children&subs.values).empty?
targets=children.map do |child|
  hits=rows.select{|r|r["key"]==[child,"false",name,"return"]}
  raise unless hits.one?
  r=hits.first
  raise unless defs.fetch(child).last==r["type"].delete_prefix("::")+".new leafable_params"
  src=File.read("#{base}/sig/#{r["path"]}")
  klass=RBS::Parser.parse_signature(src).last.find{|c|c.name.to_s==child}
  raise unless klass.super_class.name.to_s==owner
  r
end
types=targets.map{|r|r["type"]}.uniq.sort
ty=types.join(" | ")
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
path="#{out}/sig/#{row["path"]}"
key=JSON.generate([row["path"],owner,"false",name])
entry=expected.find{|e|e["key"]==key}
old="() ?{ (?) -> untyped } -> untyped"
raise unless entry["branches"]==[old] && row["type"]=="untyped"
fresh=old.sub(/untyped$/,"(#{ty})")
anchor="  private def #{name}: "
src=File.read(path)
raise unless src.lines.count(anchor+old+"\n")==1
File.write(path,src.sub(anchor+old){anchor+fresh})
entry["branches"]=[fresh]
decl=RBS::Parser.parse_signature(File.read(path)).last.find{|c|c.name.to_s==owner}
m=decl.members.grep(RBS::AST::Members::MethodDefinition).find{|x|x.name.to_s==name}
actual=read.find{|e|e["key"]==key}
actual["branches"]=m.overloads.map{|o|o.method_type.to_s}
raise unless expected==read && m.visibility==:private
row.merge!("type"=>ty,"decoded"=>ty,"status"=>"fill")
routes=targets.to_h{|r|[r["line"],[[r["type"]]]]}
routes[422]=types.map{|t|[t]}
check_branch_cover(rows,routes,out)
File.write("#{out}/certificate.json",JSON.generate([expected,read]))
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{422=>[ty,"virtual only",targets.map{|r|r["line"]}]},
  treehash:treehash,defs:defs,requires:["normal Ruby raise and lowering","closed dynamic family including mixins and singleton lookup","all three constructor postconditions, no argument escape"]}))
p rows.group_by{|r|r["key"].take(3)}.values.map{|g|g.count{|r|r["type"]=="untyped"}.then{|n|n.zero? ? :full : n==g.size ? :missing : :partial}}.tally
