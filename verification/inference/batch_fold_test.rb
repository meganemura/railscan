# frozen_string_literal: true
require_relative "batch_fold"
ARGV.each do |file|
  a = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  source = a.fetch("source")
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  model = a.fetch("model")
  run = lambda do |src,edges=rows|
    Prism.parse(src).value.statements.body.last.body.body.grep(Prism::DefNode).filter_map do |fn|
      proof = BatchFold.derive(fn,model,edges,a["boot"])
      [fn.name,proof[:result]] if proof
    end.to_h
  end
  positive = run.call(source)
  raise unless positive.size == 3 && positive.values.uniq == ["::Hash[::Integer, { amount: ::Integer, code: ::String }]"]
  raise unless run.call(source,rows.reject { _1[:name] == "quantity" }).empty?
  raise if run.call(source.sub("records[row.id]", "records.clear; records[row.id]"))[:batched]
  raise if run.call(source.sub("records = {}", "records = incoming"))[:batched]
  raise if run.call(source.sub("id: ids).find_each","id: records).find_each"))[:batched]
  raise if run.call(source.sub("select(:id,:quantity,:sku)","select(:id,:quantity)"))[:selected]
  raise if run.call(source.sub("if ids.empty?","if escape { return 1 }"))[:indexed]
  model.fetch("attributes").find { _1["name"] == "sku" }["reads"] = "::Money?"
  raise unless run.call(source).empty?
end
