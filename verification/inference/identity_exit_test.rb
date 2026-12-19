# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root,controllers:true)
positions = JSON.parse(File.read(report))["positions"]
run = ->(p) { IdentityExit.project(flow.rows,p).first }
row = flow.rows.find { _1[:key] == ["::Hydrator",:instance,:hydrate] }
original = row[:node]
state = run.call(positions)
raise unless state == {["::Hydrator",:return,:first]=>"(::Coupon | nil)",["::Hydrator",:return,:active]=>"::Coupon"}
raise unless run.call([]).empty?
['item = 0','return nil if @flag','return 42','binding.local_variable_set(:item, 1)'].each do |bad|
  ast = Prism.parse(original.slice.sub('@calls = 1',bad))
  raise unless ast.success?
  row[:node] = ast.value.statements.body.first
  raise unless run.call(positions).empty?
end
row[:node] = original
raise unless run.call(positions) == state
money = positions.map { |loc,k,decl,t| [loc,k,decl,loc.last == "first!" ? "(::Money | nil)" : t] }
raise unless run.call(money)[["::Hydrator",:return,:active]] == "(::Money | nil)"
ENV["HOLD_NARROW"] = "1"
closed = ->(p) { IdentityExit.contextual(flow.rows,p).first }
arg = ["::Hydrator",:positional,[:hydrate,0]]
ret = ["::Hydrator",:return,:hydrate]
raise unless closed.call(positions) == {arg=>"(::Coupon | nil)",ret=>"(::Coupon | nil)",["::Hydrator",:return,:first]=>"(::Coupon | nil)"}
raise if closed.call(money).key?(arg)
unknown = positions + [[["other.rb",{},{},"hydrate"],"untyped",nil,"untyped"]]
raise if closed.call(unknown).key?(ret)
