require_relative "wb_path_union"
# Two possible dispatch entries, identical declaration and equal result.
# Loss of one path is still a coverage failure.
entries=%w[one two]
facts=entries.to_h do |name|
  [name,{"owners"=>["::Parent#body"],"requires"=>["parent",name],"result"=>"::String"}]
end
run=->(alts=facts,lost=[]){PathUnion.derive(entries,alts,coverage:true,lost:lost)}
raise unless run.call[:results]==["::String"]
one=run.call(facts,["one"])
raise if one[:results] || one[:active].keys!=["two"]
raise unless run.call(facts,["parent"])[:active].empty?
raise if run.call(facts.except("two"))[:owners]
u=facts.merge("two"=>facts["two"].merge("result"=>"::Array[untyped]"))
raise if run.call(u)[:results]
updated=facts.merge("two"=>facts["two"].merge("owners"=>["::Wrapper#body"],"result"=>"::Integer"))
raise unless run.call(updated)[:results]==%w[::String ::Integer]
begin
  run.call(facts.merge("three"=>facts["one"]))
  raise "extra branch accepted"
rescue RuntimeError=>e
  raise if e.message=="extra branch accepted"
end
