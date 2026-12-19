require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="a1b62d2d1a655c6019d44a734d289f874d557063d702620b61bd32ea5b69cc2a"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="58c7066daa270550289c8c518dcc5b43d1925754294af4dad83ed84f3c60cbc5"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"ordinary controller dispatch, stable targets and no nonlocal exits",
 render:"plain, json, partial render returns String; head returns true",
 redirect:"redirect_to finishes with status assignment Integer",
 comments:"prior preview and render_created_comment bounds, scalar show_tree_lines",
 flash:"flash assignment returns String RHS",
 cache:"ordinary delete returns bool or nil",
 results:"stories iteration returns Array of Topic; comments branch assigns hydrator"
}
plans=[40,49,103,110,186].map do |id|
  r=defs.fetch(id)
  raise unless r[:signature].empty?
  deps=[:dispatch]
  sites=[]
  tree=lambda do |n|
    case n
    when nil then leaf.call("nil")
    when Prism::StatementsNode then tree.call(n.body.last)
    when Prism::IfNode then fork.call(tree.call(n.statements),tree.call(n.subsequent))
    when Prism::ElseNode then tree.call(n.statements)
    when Prism::InstanceVariableWriteNode
      raise unless n.value.slice.start_with?("CommentVoteHydrator.new(")
      deps << :results
      {put:{rhs:leaf.call("::CommentVoteHydrator")}}
    when Prism::CallNode
      sites << [n.location.start_line,n.name]
      case n.name
      when :render then deps << :render; leaf.call(s)
      when :head then deps << :render; leaf.call("true")
      when :redirect_to then deps << :redirect; leaf.call("::Integer")
      when :preview,:render_created_comment
        deps.concat([:comments,:render,:redirect])
        src=rows.find { _1[:key]==["::CommentsController","instance",n.name.to_s] }
        t=a.fetch(src[:slots].last[:index]).last
        raise unless ["::String","::String | ::Integer"].include?(t)
        leaf.call(*t.split(" | "))
      when :[]= then raise unless n.receiver.slice=="flash" && Prism::StringNode===n.arguments.arguments.last
        deps << :flash; leaf.call(s)
      when :delete then raise unless n.receiver.slice=="Rails.cache"
        deps << :cache; leaf.call("bool","nil")
      when :each then raise unless n.receiver.slice=="@search.results"
        deps << :results; leaf.call("::Array[::Topic]")
      else raise n.slice
      end
    else raise n.slice
    end
  end
  scan=lambda do |n|
    raise if %i[def_node lambda_node ensure_node rescue_node].include?(n.type)
    if Prism::ReturnNode===n
      raise if n.arguments && !n.arguments.arguments.one?
      sites << [n.location.start_line,:return]
      [tree.call(n.arguments&.arguments&.first)]
    else
      n.compact_child_nodes.flat_map { scan.call(_1) }
    end
  end
  body=r[:node].body
  t=scan.call(body).reduce(tree.call(body)) { |rest,x| fork.call(x,rest) }
  {id:id,args:[],deps:deps.uniq,tree:t,body:r[:body],sites:sites}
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
File.write("#{out}/early.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
