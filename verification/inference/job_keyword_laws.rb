# frozen_string_literal: true
require_relative "job_inventory"
require_relative "job_keywords"
app,report = ARGV
row = JSON.parse(File.read(report))["rows"].find { _1["owner"] == "::BatchJob" }
params = Inventory.sources(app).find { _1[:path] == row.fetch("path") }.fetch(:node).parameters.compact_child_nodes
a,b = row.fetch("producers").map { Sigfactory::Parameters::Call.new(**_1.transform_keys(&:to_sym)) }
infer = ->(*calls) { DeliveryKeywords.derive(params,calls,["::Customer"]) }
raise unless infer.call(a,b) == infer.call(b,a) && infer.call(a,b) == ["::Customer","::String",nil,"bool"]
raise unless infer.call(a) == ["::Customer","::String","::Integer","false"]
raise unless infer.call(b.with(keywords:b.keywords.merge("label"=>"untyped"))) == ["::Customer",nil,nil,"bool"]
raise unless infer.call(a.with(arguments:[["lvar","untyped"]]),b) == [nil,"::String",nil,"bool"]
[b.with(spread:"keyword splat"),b.with(keywords:{}),b.with(keywords:b.keywords.merge("other"=>"::Integer")),
 b.with(arguments:[]),b.with(kind:"unknown"),b.with(reached:["::Other#perform_later"])].each do |bad|
  raise unless infer.call(a,bad) == Array.new(4)
end
