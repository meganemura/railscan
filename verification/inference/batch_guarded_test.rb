# frozen_string_literal: true
require_relative "batch_write_contract"
source = File.read(File.join(__dir__,"batch_guarded.txt"))
[
  source.sub("next unless record","next if record"),
  source.sub("next unless record","next unless index[item.id]"),
  source.sub("next unless record","next unless other"),
  source.sub("record.values_at","index[item.id].values_at"),
  source.sub("next unless record","next unless record; record = external"),
  source.sub("next unless record","unless record; next; else; record = external; end")
].each { raise _1 unless BatchMulti.sites(_1).empty? }
schema = File.read(ARGV.shift)
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  model,src,boot,rbs = a.values_at("model","source","boot","raw")
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |facts|
    plan = BatchMulti.replay(src,rows,src,schema,"line_items",facts,boot,rows,boot).fetch(0)
    raise unless plan[:guard] && plan[:slots].all? { _1[:missing] == :next }
    BatchWriteContract.compare(src,rows,rbs,"LineItem",plan)
  end
  check = run.call(model)
  raise unless check[:slots].map { _1[:relation] } == [:compatible,:compatible]
  reduced = model.merge("attributes"=>model["attributes"].reject { _1["name"] == "sku" })
  raise unless run.call(reduced)[:slots].map { _1[:relation] } == [:compatible,:unknown]
  p check[:slots].map { _1.values_at(:writer,:operand,:relation) }
  check
end
raise unless runs.uniq.one?
