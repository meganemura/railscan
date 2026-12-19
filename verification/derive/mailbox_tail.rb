require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="bcf275c876a203b304d0f8ab61794e6347293fedf27bcd059f3aea36304c1dc2"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="44784e9bbf4706603eb1de8a20a79102ce40fa9215f9af8022f9bc0a9d8f7290"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"ordinary pinned calls and local returns",
 routes:"title_path returns String, array + and map preserve element bounds",
 bulk:"ActiveJob.perform_all_later returns nil on success",
 state:"mailbox ivars start nil, only listed writes, no external mutation",
 lookup:"first/find_by on model return instance or nil",
 address:"mail.to entries String, regex capture String or nil",
 bytes:"String inputs, b/encode/gsub/strip preserve String"
}
plans=[]
add=lambda do |id,args,deps,tree|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==["req"]*args.size
  plans << {id:id,args:args,deps:[:dispatch]+deps,tree:tree,body:r[:body]}
end
symbols=lambda do |n|
  case n
  when nil then leaf.call("nil")
  when Prism::StatementsNode
    raise unless n.body.size==1
    symbols.call(n.body.first)
  when Prism::IfNode
    raise if n.predicate.slice.match?(/\b(return|break|yield|next)\b/)
    fork.call(symbols.call(n.statements),symbols.call(n.subsequent))
  when Prism::SymbolNode
    raise unless /\A:\w+\z/.match?(n.slice)
    leaf.call(n.slice)
  else raise n.type.to_s
  end
end
body=defs.fetch(358)[:node].body.body
raise unless body.size==2 && body.first.slice=="time = Time.current"
add.call(358,[],[],symbols.call(body.last))
add.call(424,[],[:routes],leaf.call("::Array[::String]"))
add.call(423,[],[:bulk,:routes],leaf.call("nil"))
add.call(450,[s],[:bytes],fork.call(leaf.call(s),leaf.call(s)))
add.call(456,[s],[:bytes],leaf.call(s))
add.call(453,[],[:address],leaf.call(s,"nil"))
{451=>["@parent",["Comment.where(short_id: m[1]).first","Story.where(short_id: m[1]).first"]],
 454=>["@sending_user",["user"]]}.each do |id,(ivar,rhs)|
  root_node=Prism.parse_file(File.join(root,defs.fetch(id)[:path])).value
  writes=[]
  walk=lambda do |n|
    if n.type.to_s.start_with?("instance_variable_") && n.respond_to?(:name) && n.name.to_s==ivar
      unless Prism::InstanceVariableReadNode===n
        raise unless Prism::InstanceVariableWriteNode===n
        writes << n.value.slice
      end
    end
    n.compact_child_nodes.each { walk.call(_1) }
  end
  walk.call(root_node)
  raise unless writes==rhs
  ts=writes.map { _1=="user" ? "::User" : "::"+_1.split(".").first }
  add.call(id,[],[:lookup,:state]+(id==454 ? [:address] : []),
    {memo:{old:leaf.call(*ts),rhs:leaf.call(*ts,"nil")}})
  plans.last[:writes]=writes
end
Dir.mkdir(out)
file="#{out}/trees.json"
File.write(file,JSON.generate(plans.map { _1[:tree] }))
rule="#{__dir__}/ActionTree.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,ts|
  next unless (p[:deps].map(&:to_s)&cut).empty?
  r=defs.fetch(p[:id])
  owner,side,name=r[:key]
  ret=ts.join(" | ")
  p[:result]=ret
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/mail.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
