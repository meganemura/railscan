# frozen_string_literal: true
require_relative "delivery_state"
root = ARGV.fetch(0)
d = DeliveryState.new(root)
owner = "::ArchiveJob"
key = [owner,:arg,0]
state,proof = d.solve([],[],"state")
raise unless state[key] == "::Coupon" && state[[owner,:ivar,:@coupon]] == "(::Coupon)?"
raise if d.solve([],[],"open").first.key?(key)
tasks = proof.find { _1[:owner] == owner && _1[:tasks] }.fetch(:tasks)
raise unless tasks.size == 1 && tasks.first.dig(:proof,:domain) == "::Integer"
sigs = Inventory.index(d.base)
row = tasks.first
raise if TaskDeliveries.resolve(row.merge(via:row[:via].merge(projection:[["code"]])),d.facts,sigs)
raise if TaskDeliveries.resolve(row.merge(unary:false),d.facts,sigs)
raise if TaskDeliveries.resolve(row.merge(job:nil),d.facts,sigs)
raise if TaskDeliveries.resolve(row,d.facts,sigs.merge(["::Coupon",:singleton,:newest_first]=>[]))
raise if TaskDeliveries.resolve(row,d.facts,sigs.merge(["::Coupon",:instance,:id]=>[]))
# Recompute under an additional unknown delivery, then restore.
d.instance_variable_set(:@tasks,tasks + [row.merge(proof:nil)])
raise if d.solve([],[],"state").first.key?(key)
d.instance_variable_set(:@tasks,tasks)
raise unless d.solve([],[],"state").first[key] == "::Coupon"
