# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
report = JSON.parse(File.read(file))
group = report["evidence"].find { _1["group"] == "omitted" }
raise unless group.fetch("claims") == [[["::ShippingQuote","default_keyword","express"],"false"]]
raw = group["origins"].first.fetch("incoming").first
call = Struct.new(*raw.keys.map(&:to_sym)).new(*raw.values)
spaces = flow.facts["namespaces"].group_by { _1["name"] }
run = ->(cs,hosts=[]) { OmittedDefaults.solve(flow.rows,cs,hosts,spaces).first }
raise unless run.call([call]).values == ["false"]
raise unless run.call([]).empty?
raise unless run.call([call],["ShippingQuote"]).empty?
other = call.dup
other.keywords = {"express"=>["true","bool"]}
raise unless run.call([call,other]).empty?
other.keywords = {}
other.spread = true
raise unless run.call([call,other]).empty?
other.spread = nil
other.kind = "untyped"
raise unless run.call([call,other]).empty?
