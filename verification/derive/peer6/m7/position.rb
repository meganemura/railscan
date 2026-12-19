require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={"app/models/concerns/positionable.rb"=>"03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a",
      "app/controllers/books/leaves/moves_controller.rb"=>"e0b8e36d3043875e5a80cfa8e68dfab02957281ceccb4f23ddaea28ded834c92",
      "db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
      "app/models/leaf.rb"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
      "app/controllers/leafables_controller.rb"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6"}
pins.each{|f,h|pin("#{app}/#{f}",h)}
writes=[]
Dir.glob("#{app}/{app,lib}/**/*.rb").sort.each do |file|
  res=Prism.parse_file(file)
  raise file unless res.success?
  todo=[res.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless n.respond_to?(:name) && n.name==:@rebalance_required
    next if Prism::InstanceVariableReadNode===n
    raise unless Prism::InstanceVariableWriteNode===n && file=="#{app}/#{pins.keys.first}"
    writes<<n.value.slice
  end
end
raise unless writes.sort==%w[false true]
rows=JSON.parse(pin("#{prior}/decoded.json","d3dca0879246ada5bffcf3c620ee3738e14a27c2f7556e6231ff011a2f736ed6"))
e,d=JSON.parse(pin("#{prior}/certificate.json","131ced9728d633e3f54df783d8a49278a56a5bdc66bb8426292efecd3c8ac472"))
raise unless e==d
raise unless [158,189,822,829].map{|i|rows.fetch(i-2)["type"]}==%w[::Leaf ::Integer ::Integer bool]
log,ok=Open3.capture2e("lean",File.join(__dir__,"Position.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
premises={1001=>"Book leaves association, noncomposite key find(Array(ids)) on normal return",
  1002=>"closed two move sites, no dynamic callers, stable Leaf dispatch, no array mutation",
  1003=>"scalar string or nil position, standard to_i",
  1004=>"with_lock returns body or nil on rollback; no nonlocal exit",
  1005=>"ungrouped float extrema or nil, integer gap, standard arithmetic, setter returns RHS to expression",
  1006=>"initial nil, complete boolean writes including callbacks, no C or reflective writers",
  1007=>"ungrouped integer count, standard Float arithmetic"}
num="(::Integer | ::Float)"
rules={188=>["::Array[::Leaf]",1001],423=>["::Leaf",158,1002],
  818=>["::Array[::Leaf]",188,423,1002],819=>["::Integer",189,1002,1003],
  814=>["::Array[::Leaf]",818,1002],815=>["::Integer",819,1002],
  820=>["bool?",829,1004],187=>["bool?",820,188],424=>["bool?",820,1003],
  823=>["::Float",822,1007],824=>[num,1005],825=>[num,1005],828=>["bool?",1006]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,writes:writes,premises:premises,rules:rules,
  withdrawal:"discard overlay if any premise changes; manual mapping to Position.lean"}))
apply_overlay(prior,out,rows,e,d,rules)
