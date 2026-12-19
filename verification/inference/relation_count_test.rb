# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:grouped] }
run = -> { RelationCount.track(row,data["positions"],flow.facts["models"],boot) }
raise unless run.call[:proof][:history].last.last == [:plain,:grouped]
origin = boot["entries"].find { _1["name"] == "Order" }
{"defaults"=>true,"count_owner"=>"Array","where_owner"=>"Other"}.each do |k,v|
  saved = origin[k]
  origin[k] = v
  raise if run.call
  origin[k] = saved
end
source = File.read(File.join(root,row[:path]))
original = row[:node]
[["is_a? Hash","is_a? Array"],["group(:status)","group(:missing)"],["dup.count","dup.count(:total)"],
 ["query = query.group", "query = other.group"],["if @split","if (@split = alter(query))"]].each do |a,b|
  ast = Prism.parse(source.sub(a,b))
  raise unless ast.success?
  row[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :grouped }
  raise b if run.call
end
row[:node] = original
raise unless run.call
