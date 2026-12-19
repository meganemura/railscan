# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
positions = JSON.parse(File.read(report)).fetch("positions")
run = lambda do |name|
  row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,name] }
  RelationCount.track(row,positions,flow.facts["models"],boot)
end
raise unless run.call(:simple)[:proof][:scope][:edges].first[:key] == ["Coupon","redeemable"]
key = ["Coupon","redeemable"]
sites = boot.fetch("scopes").fetch(key)
orig = sites.first.first
sites.first[0] = Prism.parse("group(:percent)").value.statements.body.first
raise if run.call(:simple)
raise unless run.call(:grouped)
sites.first[0] = Prism.parse("where(percent: 50).merge(Order.billing)").value.statements.body.first
raise if run.call(:grouped)
sites.first[0] = orig
sites << sites.first
raise if run.call(:simple)
sites.pop
raise unless run.call(:simple)
