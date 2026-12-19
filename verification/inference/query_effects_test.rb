# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
positions = JSON.parse(File.read(file))["positions"]
boot = RelationCount.load_boot(root)
rows = flow.rows.select { _1[:key].first == "::FilterQuery" }.to_h { [_1[:key].last,_1] }
evaluate = ->(key,p) { RelationCount.track(rows.fetch(key),p,flow.facts["models"],boot) }
raise unless evaluate.call(:grouped,positions)[:proof][:history].last.last == [:plain,:grouped]
raise unless evaluate.call(:simple,positions)[:proof][:history].last.last == [:plain]
raise if evaluate.call(:simple,positions.reject { _1.first.last == "merge!" })
row = rows[:simple]
src = File.read(File.join(root,row[:path]))
["other(query)","query = Order.all","query.group!(:status)","return nil","query.merge!(unknown)"].each do |bad|
  ast = Prism.parse(src.sub("if state == :paid","if state == :paid; #{bad}"))
  raise unless ast.success?
  row[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :simple }
  raise bad if evaluate.call(:simple,positions)
end
