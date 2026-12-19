require "json"
require "digest"
require "prism"
require "rbs"
root,ir,table,lines=ARGV
def read(path,sha)
  data=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(data)==sha
  data
end
rows=JSON.parse(read(ir,"459a13d77247182d9f2494e44fb802c5d3e85711f747334c89dee921d3f34d4c"))
tsv=read(table,"9ea4d88404a6c9e3fd1d2c4f255d9124dc3beaf6ab243ba14c973b59b3d3e2cd").lines
stage=JSON.parse(read(lines,"5ec95967939cd683a98df7a48ea401c4cfafa48b1a668791953d95270fe64973")).fetch("s4")
def node(op,arg="",*xs)
  {"node"=>{"op"=>op,"arg"=>arg,"xs"=>xs}}
end
out=(stage.fetch("candidate") & stage.fetch("witness")).filter_map do |line|
  owner,side,name,slot,ty=tsv.fetch(line-1).chomp.split("\t")
  next unless side=="false" && slot=="return"
  hits=rows.select{|r|!r["singleton"] && "::"+r["owner"]==owner && r["name"]==name}
  next unless hits.one? && hits.first["params"].empty?
  row=hits.first
  src=read(File.join(root,row.fetch("file")),row.fetch("sha"))
  tree=Prism.parse(src)
  raise unless tree.success?
  stack=[tree.value]
  defs=[]
  until stack.empty?
    n=stack.pop
    defs << n if Prism::DefNode===n && n.location.start_offset==row["start"]
    stack.concat(n.compact_child_nodes)
  end
  d=defs.first
  raise unless defs.one? && !d.receiver && d.name.to_s==name && d.location.end_offset==row["stop"]
  if d.body.nil?
    expr=node("nil")
  else
    next unless Prism::StatementsNode===d.body && d.body.body.one?
    put=d.body.body.first
    next unless Prism::InstanceVariableWriteNode===put
    rhs=case put.value
    when Prism::TrueNode then node("true")
    when Prism::StringNode then node("str",put.value.unescaped)
    else next
    end
    expr=node("seq","",node("put",put.name.to_s,rhs))
  end
  raise unless expr==row.fetch("ir") && RBS::Parser.parse_type(ty).to_s==ty
  {line:line,expr:expr,ty:ty,file:row["file"],sha:row["sha"],span:row.values_at("start","stop")}
end
puts JSON.generate(out)
if ARGV[4]
  raise unless stage.fetch("witness").include?(586) && stage.fetch("candidate").include?(586)
  owner,side,name,slot,ty=tsv.fetch(585).chomp.split("\t")
  raise unless [owner,side,name,slot]==%w[::Mod::ModController false default_periods return] &&
    RBS::Parser.parse_type(ty).to_s=="::Array[::String]"
  hits=rows.select{|r|!r["singleton"] && "::"+r["owner"]==owner && r["name"]==name}
  raise unless hits.one? && hits.first["params"].empty?
  r=hits.first
  src=read(File.join(root,r["file"]),r["sha"])
  raise unless src.byteslice(r["start"]...r["stop"])=="def default_periods\n    @periods ||= %w[1d 2d 3d 1w 1m]\n  end"
  lit=node("array","",*%w[1d 2d 3d 1w 1m].map{|s|node("str",s)})
  raise unless r.fetch("ir")==node("seq","",node("or","",node("field","@periods"),node("put","@periods",lit)))
  File.write(ARGV[4],JSON.generate({line:586,ty:ty,row:r}))
end
if ARGV[5]
  branches=[18,140,147,1032].map do |line|
    raise unless stage.fetch("witness").include?(line) && stage.fetch("candidate").include?(line)
    owner,side,name,slot,ty=tsv.fetch(line-1).chomp.split("\t")
    raise unless side=="false" && slot=="return" && RBS::Parser.parse_type(ty).to_s==ty
    hits=rows.select{|r|!r["singleton"] && "::"+r["owner"]==owner && r["name"]==name}
    raise unless hits.one? && hits.first["params"]==(line==18 ? [] : [["req","user"]])
    r=hits.first
    src=read(File.join(root,r["file"]),r["sha"])
    raise unless src.byteslice(r["start"]...r["stop"]).start_with?("def #{name}"+(line==18 ? "\n" : "(user)"))
    r.merge("sourceLine"=>r.fetch("line"),"line"=>line,"ty"=>ty)
  end
  File.write(ARGV[5],JSON.generate(branches))
end
