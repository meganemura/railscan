# frozen_string_literal: true
require_relative "delivery_state"
flow = DeliveryState.new(ARGV.first,rest:true)
report = JSON.parse(File.read(ARGV.last))
proof = report.fetch("evidence").find { _1["group"] == "enqueue" }
raise unless proof.fetch("claims").size == 5 && proof.fetch("conflicts").empty?
row = flow.rows.find { _1[:key] == ["::EnqueueBatch",:instance,:update] }
origin = proof["origins"].find { _1["source"].first.last == "update" }
site = Struct.new(:name,:path,:line,:kind,:reached,:receiver_type,keyword_init:true)
call = site.new(**origin["site"].slice(*site.members.map(&:to_s)).transform_keys(&:to_sym))
sites = report.fetch("positions")
derive = lambda do |replacement,calls=[call],jobs=flow.jobs|
  source = File.read(File.join(ARGV.first,row[:path])).sub("return false",replacement)
  ast = Prism.parse(source)
  raise unless ast.success?
  node = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :update }
  EnqueueExit.derive(row.merge(node:node),sites,calls,jobs)
end
raise unless derive.call("return false")[1] == "(::BatchJob | false | nil)"
raise unless derive.call("return")
raise if derive.call("return true") || derive.call("return @record")
raise if derive.call("return false",[call,call]) || derive.call("return false",[call],{})
call.receiver_type = "singleton(::OtherJob)"
raise if derive.call("return false")
