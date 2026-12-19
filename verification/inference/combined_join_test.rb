# frozen_string_literal: true
require_relative "combined_join"
root = ARGV.fetch(0)
%w[scarp steep].each do |c|
  lexical,positions = %w[rows pos].map { JSON.parse(File.read("#{root}/#{c}-#{_1}.json")) }
  src = []
  methods = lexical["rows"].map do |r|
    key = r.fetch_values("owner","singleton","name")
    fields = [*r["params"].map { _1["name"] },nil].map.with_index do |param,i|
      idx = src.length
      id = [[key[0],key[1] ? "singleton" : "instance",key[2]],*r.fetch_values("path","sha","site"),i]
      src << {"index"=>idx,"id"=>JSON.generate(id),"match"=>[key,param,"outside_slice","matched"]}
      {"param"=>param,"typed"=>false,"index"=>idx,"status"=>"outside_slice"}
    end
    {"key"=>key,"location"=>[r["path"],r["site"].first,r["sha"]],"binding"=>"matched","fields"=>fields}
  end
  bridge = {"summary"=>{"slots"=>src.size,"derived"=>0},"methods"=>methods,"source"=>src}
  run = -> { CombinedJoin.link(bridge,lexical,positions) }
  baseline = run.call
  raise unless baseline[:stage]["conditional"] == 12
  row = methods.find { _1["key"] == ["::PagingController",false,"direct"] }
  row["binding"] = "location_missing"
  raise unless run.call[:stage]["conditional"] == 11
  row["binding"] = "matched"
  field = row["fields"].last
  field["typed"] = true
  bridge["summary"]["derived"] = 1
  field["type"] = "::Money?"
  raise unless run.call[:stage]["conflict"] == 1
  field["type"] = "::Integer"
  raise unless run.call[:stage]["already_present"] == 1
  row["location"][2] = "changed"
  raise unless run.call[:stage]["identity_mismatch"] == 1
  p [c,baseline[:stage]]
end
