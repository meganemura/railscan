require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="102a3df7759e57cb4f7654237aeb07ac0722063a0abd4f14f17327c91f62430a"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="63fb200e36a9666ef0d7bc10a4a778b7c6e4632c673bfdc24c3b1bb5e6949c87"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
laws={
  "batch"=>"ordinary Rails find_each/in_batches with block returns nil on loaded and unloaded completion",
  "story"=>"signed-in or anonymous story callbacks, prior ids array or absent, Relation#each delegates to records",
  "traffic"=>"literal tuples, no array mutation, bare break returns nil",
  "dirty"=>"ordinary clear_attribute_changes returns its each receiver, query result has String keys, recursive headline and nil topic",
  "counter"=>"expired starts at zero and increments by one after unlink",
  "dispatch"=>"pinned body and API semantics, no additional nonlocal control"
}
raise unless (cut-laws.keys).empty?
spec={
  17=>["story","::Array[::Story]",["::Story | nil","bool","::Array[::Integer] | nil"]],
  18=>["traffic","::Array[[ ::Integer, ::Symbol, ::String ]]",[]],
  77=>["batch","nil",[]],425=>["batch","nil",[]],587=>["batch","nil",[]],
  696=>["batch","nil",[]],883=>["batch","nil",[]],
  1036=>["dirty","::Array[::String]",[]],955=>["dirty","nil",[]],
  1066=>["counter","::Integer",[]]
}
plans=spec.map do |id,(law,done,args)|
  r=defs.fetch(id)
  body=r[:node].body
  last=body.body.last
  if %w[batch story traffic].include?(law)
    raise unless last.block && (law=="batch" ? [:find_each,:find_in_batches] : [:each]).include?(last.name)
  end
  exits=[]
  walk=lambda do |n|
    case n
    when Prism::ReturnNode,Prism::BreakNode
      exits << (case n.arguments&.slice
      when nil then "nil"
      when "true" then "true"
      else raise n.slice
      end)
    when Prism::RedoNode,Prism::RetryNode,Prism::EnsureNode then raise n.slice
    end
    n.compact_child_nodes.each { walk.call(_1) }
  end
  walk.call(body)
  if id==955
    raise unless last.slice.include?("headline.update_cached_columns") && last.slice.include?("topic&.update_cached_columns")
    exits += ["::Array[::String]"]
  end
  raise if law=="batch" && !exits.empty?
  {slot:id,args:args,done:done,exits:exits,deps:[law,"dispatch"],body:r[:body]}
end
Dir.mkdir(out)
path="#{out}/loops.json"
File.write(path,JSON.generate(plans.map { _1.slice(:done,:exits) }))
rule="#{__dir__}/LoopResult.lean"
log,ok=Open3.capture2e("lean","--run",rule,path)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size && bounds[7].sort==bounds[8].sort
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,types|
  next unless (cut & p[:deps]).empty?
  r=defs.fetch(p[:slot])
  owner,side,name=r[:key]
  raise unless r[:signature].size==p[:args].size
  args=r[:signature].zip(p[:args]).map { |(kind,k),t| {"req"=>"","key"=>"?#{k}: "}.fetch(kind)+"(#{t})" }
  ret=types.join(" | ")
  p[:result]=ret
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    i=slot[:index]
    raise if a[i].last
    a[i][1]=t
  end
  text << "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{args.join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/loop_plans.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
