require "action_controller"
require_relative "wb_expect_single"
def accepted?(source)
  tree=Prism.parse(source)
  raise unless tree.success?
  ExpectSingle.shape?(tree.value.statements.body.first)
end
raise unless accepted?("p.expect(doc: [:a,:b])")
["p.expect(:doc)","p.expect(doc: [])","p.expect(doc: [[:a]])",
 "p.expect(doc: [:a], other: [:b])","p.expect(doc: [*fields])","p.expect(**filters)"].each{|s|raise s if accepted?(s)}
params=ActionController::Parameters
[false,nil,"text",3].each do |v|
  out=params.new(doc:{a:v}).expect(doc:[:a])
  raise unless params===out && out.permitted? && out[:a]==v
end
[nil,false,"text",[],[{a:1}],{b:1}].each do |v|
  begin
    params.new(doc:v).expect(doc:[:a])
    raise
  rescue ActionController::ParameterMissing
  end
end
raise unless Array===params.new(doc:[1]).expect(doc:[])
raise unless Array===params.new(doc:[{a:1}]).expect(doc:[[:a]])
raise unless Array===params.new(doc:{a:1},more:{a:1}).expect(doc:[:a],more:[:a])
puts "single filter controls ok"
events=[]
begin
  nil.update!(begin
    events<<:argument
    params.new.expect(doc:[:a])
  end)
rescue ActionController::ParameterMissing
  events<<:missing
end
begin
  nil.update!(begin
    events<<:second
    params.new(doc:{a:1}).expect(doc:[:a])
  end)
rescue NoMethodError => error
  raise unless error.name==:update!
  events<<:nil_dispatch
end
raise unless events==[:argument,:missing,:second,:nil_dispatch]
