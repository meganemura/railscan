# frozen_string_literal: true
require_relative "delivery_state"
require "tempfile"
root,file = ARGV
report = JSON.parse(File.read(file))
flow = DeliveryState.new(root,controllers:true)
e = report["evidence"].find { _1["partition"] }
raise unless e && e["partition"].size == 1 && e["partition"].first["hosts"] == ["ActiveModel::Errors"]
call = Struct.new(:receiver,:path,:line,:reached).new(nil,e["partition"].first["call"]["path"],e["partition"].first["call"]["line"],[])
test = -> { ConstructorPartition.solve(root,flow.rows,[call],[]) }
raise unless test.call == ["ActiveModel::Errors"]
call.receiver = "unknown"
raise if test.call
call.receiver = nil
data = JSON.parse(File.read(ENV.fetch("CTOR_HOSTS")))
Tempfile.create do |f|
  ENV["CTOR_HOSTS"] = f.path
  data["hosts"].clear
  f.write(JSON.generate(data))
  f.flush
  raise if test.call
end
