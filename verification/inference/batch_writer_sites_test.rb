# frozen_string_literal: true
require_relative "batch_writer_sites"
schema = File.read(ARGV.shift)
raise unless ARGV.size == 2
pairs = ARGV.map do |file|
  a = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  model,src,boot,rbs = a.values_at("model","source","boot","raw")
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |text=src,calls=rows,id=boot|
    BatchWriterSites.derive(text,schema,"line_items",model,boot,calls,id,rbs)
  end
  proof = run.call.fetch(0)
  p proof[:writes].compact.map { _1.values_at(:line,:target,:operand) }
  raise unless proof[:writes].compact.size == 2
  raise if run.call(src,rows,"other")
  raise unless run.call(src+"\nclass LineItem; def review_score=(v); end; end").first[:writes].compact.size == 1
  raise unless run.call(src,rows.reject { _1[:name] == "review_score=" }).first[:writes].compact.size == 1
  model["virtual_attributes"].find { _1["name"] == "review_label" }["writes"] = "::Money?"
  raise unless run.call.first[:writes].compact.size == 1
  proof
end
raise unless pairs.uniq.one?
