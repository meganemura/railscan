# frozen_string_literal: true
require_relative "batch_write_contract"
schema = File.read(ARGV.shift)
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  model,src,boot,rbs = a.values_at("model","source","boot","raw")
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  plan = BatchMulti.replay(src,rows,src,schema,"line_items",model,boot,rows,boot).fetch(0)
  run = ->(text,calls=rows) { BatchWriteContract.compare(src,calls,text,"LineItem",plan) }
  check = run.call(rbs)
  raise unless check[:slots].map { _1[:relation] } == [:missing_key_nil,:missing_key_nil]
  raise if run.call(rbs,rows.reject { _1[:name] == "each" })
  optional = run.call(rbs.sub("def sku=: (::String)", "def sku=: (::String?)"))
  raise unless optional[:slots].map { _1[:relation] } == [:missing_key_nil,:compatible]
  p check[:slots].map { _1.values_at(:writer,:operand,:relation) }
  check
end
raise unless runs.uniq.one?
