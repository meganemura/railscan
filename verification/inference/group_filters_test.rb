# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
positions = JSON.parse(File.read(file)).fetch("positions")
models = flow.facts.fetch("models")
rows = flow.rows.select { _1[:key].first == "::GroupedTotals" }
key = ["::GroupedTotals",:return,:scoped]
run = ->(p) { GroupTap.solve(rows,models,p).first }
ENV["GROUP_FILTERS"] = "0"
baseline = run.call(positions)
raise unless baseline.size == 2 && !baseline.key?(key)
ENV["GROUP_FILTERS"] = "1"
raise unless run.call(positions) == baseline.merge(key=>"::Hash[::Integer?, ::Integer]")
raise unless run.call(positions.reject { _1.first.last == "where" }) == baseline
origin = GroupTap.solve(rows,models,positions).last.find { _1[:key] == key }
raise unless origin[:filters].size == 5
origin[:filters].each do |site|
  raise if run.call(positions - [site]).key?(key)
  raise if run.call(positions + [site]).key?(key)
  altered = positions.map { |s| s == site ? [site.first,"typed",["::Other#where"],site.last] : s }
  raise if run.call(altered).key?(key)
  raise if run.call(positions + [[site.first,"untyped",nil,"untyped"]]).key?(key)
end
row = rows.find { _1[:key].last == :scoped }
source = File.read(File.join(root,row[:path]))
["merge(unknown)","group(:id)","select(:id)","where((return :different if @flag; 1))"].each do |bad|
  parsed = Prism.parse(source.sub('where("id > ?", 1)',bad))
  raise unless parsed.success?
  row[:node] = parsed.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :scoped }
  raise bad if run.call(positions).key?(key)
end
