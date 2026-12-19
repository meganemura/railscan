# frozen_string_literal: true
require_relative "batch_multi"
schema = File.read(ARGV.shift)
sample = File.read(File.join(__dir__,"batch_multi.txt"))
raise unless BatchMulti.sites(sample).one?
[
  sample.sub("items.each","index = other; items.each"),
  sample.sub("items.each","(index = other).each"),
  sample.sub("|item|","|item; index|"),
  sample.sub("index[item.id]","other[item.id]"),
  sample.sub(":amount,:code",":amount,unknown"),
  sample.sub("item.received_code","other.received_code")
].each { raise _1 unless BatchMulti.sites(_1).empty? }
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  model,src,boot = a.values_at("model","source","boot")
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |cols,calls=rows|
    subset = model.merge("attributes"=>model.fetch("attributes").reject { cols.include?(_1["name"]) })
    BatchMulti.replay(src,calls,src,schema,"line_items",subset,boot,rows,boot)
  end
  plans = [[],["sku"],["quantity"],["id"]].map { run.call(_1).fetch(0) }
  observed = plans.map { |plan| plan[:slots].map { _1[:operand] } }
  raise observed.inspect unless observed == [["::Integer?","::String?"],["::Integer?",nil],[nil,"::String?"],[nil,nil]]
  raise unless run.call([],rows.reject { _1[:name] == "selected" }).empty?
  raise unless run.call([],rows.reject { _1[:name] == "[]" }).empty?
  p [observed,plans.first[:observed]]
  plans
end
raise unless runs.uniq.one?
