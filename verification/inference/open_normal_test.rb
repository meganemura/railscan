# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
rows = DeliveryState.new(root,controllers:true).rows
sites = JSON.parse(File.read(file)).fetch("positions")
key = ["::LineItem",:return,:quantity_text=]
run = ->(p) { OpenNormal.solve(rows,p).first }
raise unless run.call(sites) == {key=>"::Integer",["::Money::Type",:return,:type]=>":integer",
  ["::TypedId::Type",:return,:type]=>":integer"}
raise if run.call([]).key?(key)
raise unless run.call([]).size == 2
changed = sites.map { |k,s,d,t| [k,s,d,k.last == "Integer" ? "(::Money | nil)" : t] }
raise if run.call(changed).key?(key)
# A writer's actual return and the value of Ruby assignment are distinct.
klass = Class.new do
  def amount=(_value)
    :different
  end
  def assign(x) = self.amount = Integer(x, exception: false) || 0
end
obj = klass.new
raise unless obj.assign("12") == 12 && obj.assign(Object.new) == 0 && obj.send(:amount=,12) == :different
