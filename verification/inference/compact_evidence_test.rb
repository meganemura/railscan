# frozen_string_literal: true
require_relative "collection_pipeline"
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a,b,c = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  source = a["source"]
  snap = b["after"]
  detail = snap.fetch("detail")
  rows = snap["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |d,calls=rows|
    CollectionPipeline.solve(source,"Order",a["model"],calls,a["boot"],detail:d)
  end
  original = rows.find { _1[:line] == 70 && _1[:name] == "compact" }
  before = run.call(nil)
  proof = run.call(detail)
  raise unless proof.fetch(:group_total)[:result] == "::Integer"
  if original[:kind] == "unknown"
    raise if before[:compact_groups]
    raise unless proof[:compact_groups][:witnesses].last[:original] == "unknown"
    raise if run.call(detail.merge("status"=>"error"))[:compact_groups]
    raise if run.call(detail.merge("path"=>"other.rb"))[:compact_groups]
    target = detail["calls"].find { _1["method_name"] == "compact" && _1.dig("start","line") == 70 }
    [{"start"=>{"line"=>70,"column"=>33}},{"method_decls"=>[]},{"kind"=>"error"},
     {"receiver_type"=>"::Array[untyped]"},{"return_type"=>"::Array[::String]"}].each do |change|
      altered = detail["calls"].map { _1.equal?(target) ? _1.merge(change) : _1 }
      raise if run.call(detail.merge("calls"=>altered))[:group_total]
    end
    raise if run.call(detail.merge("calls"=>detail["calls"]+[target]))[:compact_groups]
    raise if run.call(detail,rows+[original])[:compact_groups]
    raise if run.call(detail,rows.map { _1.equal?(original) ? _1.merge(kind:"error") : _1 })[:compact_groups]
  end
  raise unless c["facts"].keys.sort == proof.keys.map(&:to_s).sort
  raise unless c["final"]["diagnostics"] == a["before"]["diagnostics"] && c["final"]["failed"].empty?
  [a["boot"],source,c["input"],c["final"]["results"].map { _1.values_at("line","name","body") }]
end
raise unless runs.uniq.one?
