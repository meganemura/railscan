require_relative "origin_index"
require_relative "mint_replay"
require "ripper"
require "rbs"
require "open3"
root,base,app,projection,out=ARGV
graph=JSON.parse(pin("#{root}/bcut1/impact.json","f0349bf49bc8d08e63cec8c7ce6479ddf33ec028d9673683ef7c09aec8d68763"))
rows=JSON.parse(pin("#{projection}/decoded.json","abbde00ca8f4591ebbf29f29d168e3b43efc7c38ca3a363ee1663ca14bcf9033"))
events=JSON.parse(pin("#{root}/ajsret1/events.json","dd68938e928efd6500ef375cace1dd4f0b8127d2fb14bbd63acd1749927739b8"))
initial=pin(base,"9ea193f98508bc21613b3682b50170ed74f822df90184ed89b7bac309efdb0d4").lines(chomp:true)
missing=rows.reject{|r|r["type"]=="untyped"||graph["rules"].key?(r["line"].to_s)}
groups=missing.group_by do |r|
  last=events.reverse.find{|e|e[1]==r["key"]}
  if last
    raise unless last[3]==r["type"]
    last.first
  elsif initial.fetch(r["line"]-1).split("\t")==r["key"]+[r["type"]]
    "base"
  else
    "intermediate"
  end
end
raise unless [missing.size,groups["base"].size,groups["intermediate"].size]==[348,166,115]
Dir.mkdir(out)
File.write("#{out}/inventory.json",JSON.generate(groups))
index=Hash.new{|h,k|h[k]=[]}
pins=Dir.chdir(app){Dir["app/**/*.rb"].sort}.to_h do |path|
  raw=File.binread("#{app}/#{path}")
  tree=Prism.parse(raw.force_encoding("UTF-8"))
  raise path unless tree.success?
  OriginIndex.index(tree.value).each{|span,(*key,node)|index[key]<<[path,span,node]}
  [path,Digest::SHA256.hexdigest(raw)]
end
raise unless Digest::SHA256.hexdigest(pins.map{|p,h|p+"\0"+h}.join)=="1d79ebc432be7527252082cb9b4e1230e77299d15f31bb9fc908aed0cf932ed4"

def site(n)
  "#{n.location.start_offset}:#{n.location.end_offset}"
end
def lower(n)
  case n
  when Prism::StatementsNode
    *pre,last=n.body
    pre.reverse.inject(lower(last)){|tree,x|{pre:{key:site(x),rest:tree}}}
  when Prism::IfNode,Prism::UnlessNode
    pos=lower(n.statements)
    neg=lower(n.is_a?(Prism::IfNode) ? n.subsequent : n.else_clause)
    pos,neg=neg,pos if n.is_a?(Prism::UnlessNode)
    {test:{pred:site(n.predicate),yes:pos,no:neg}}
  when Prism::CallNode
    raise n.slice unless n.name==:raise && !n.receiver && !n.block && n.arguments.arguments.one?
    {fail:{site:site(n),arg:site(n.arguments.arguments.first)}}
  when nil then "skip"
  else raise n.slice
  end
end
empty=[]
guards=[]
ledger={}
groups["base"].select{|r|r["type"]=="nil"}.each do |row|
  owner,side,name,slot=row["key"]
  hits=index[[owner,side,name]]
  raise row.inspect unless hits.one? && slot=="return"
  path,span,node=hits.first
  id=row["line"]
  decls=RBS::Parser.parse_signature(File.read("#{projection}/sig/#{row["path"]}")).last
  ms=decls.select{|d|[owner,owner+"::_Record"].include?(d.name.to_s)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
  defs=ms.select{|m|m.name.to_s==name && m.kind==:instance}
  raise unless side=="false" && defs.one? && defs.first.overloads.one?
  ty=defs.first.overloads.first.method_type.type.return_type
  raise unless ty.is_a?(RBS::Types::Bases::Nil)
  data={path:path,sha:pins.fetch(path),span:span,result:ty.to_s}
  if !node.body
    ripper=Ripper.sexp(node.slice).dig(1,0,3)
    empty<<{site:"#{owner}##{name}",source:path,prism:true,ripper:ripper==[:bodystmt,[[:void_stmt]],nil,nil,nil],result:ty.to_s}
    data[:kind]="empty"
  elsif id==6
    call=node.body.body.fetch(0)
    raise unless node.body.body.one? && call.name==:find_each && call.block
    pin("#{root}/rails/batches.rb","e6eab25448ec04644857617227978b6589b4c2a4359f0d356f06d36697aba81d")
    data[:kind]="batch"
  else
    data[:kind]="guard"
    data[:tree]=lower(node.body)
    guards<<data.slice(:tree,:result)
  end
  ledger[id]=data
end
raise unless [empty.size,guards.size,ledger.size]==[11,7,19]
File.write("#{out}/ledger.json",JSON.pretty_generate(ledger))
def replay(out,name,rows,expected)
  file="#{out}/#{name}.json"
  File.write(file,JSON.generate(rows))
  log,status=Open3.capture2e("lean","--run","#{__dir__}/#{name}.lean",file)
  puts log
  raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==expected
end
replay(out,"EmptyReturn",empty,[11,[true,false,false,false]])
replay(out,"NilGuard",guards+guards.map{|g|g.merge(result:"bool")},[true]*7+[false]*7)
