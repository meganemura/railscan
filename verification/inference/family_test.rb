# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:grouped] }
positions = JSON.parse(File.read(file))["positions"]
check = ->(p) { TotalCount.classify(row,:@results_count,flow.facts["models"],p,boot) }
raise unless check.call(positions).last[:source].size == 3
%w[accessible for_display matching joins!].each do |name|
  raise name if check.call(positions.reject { _1.first.last == name })
end
%w[not_sent pending_items open_items accessible for_display matching].each do |name|
  key = ["Order",name]
  entry = boot["scopes"].delete(key)
  raise name if check.call(positions)
  boot["scopes"][key] = entry
end
if ARGV[2]
  index = CountScopeGraph.index(ARGV[2])
  # Source-only inventory. No inferred or simulated runtime facts.
  model = {"name"=>"Comment","scopes"=>index.keys.select { _1.first == "Comment" }.map(&:last)}
  %i[accessible_to_user for_presentation search].zip([1,0,1]).each do |key,n|
    proof = RelationFamily.scope(index,model,key,n)
    raise key.to_s unless proof
    p proof[:pair]
  end
end
