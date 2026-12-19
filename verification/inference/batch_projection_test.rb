# frozen_string_literal: true
require_relative "batch_projection"
schema = File.read(ARGV.shift)
raise unless ARGV.size == 2
traces = ARGV.map do |file|
  raw = JSON.parse(File.foreach(file).find { _1.start_with?("{") })
  model,src,boot = raw.values_at("model","source","boot")
  rows = raw["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |calls=rows,text=src|
    BatchProjection.analyze(text,schema,"line_items",model,boot,calls,boot)
  end
  original = run.call
  raise unless original.size == 3 && original.all? { _1[:fields].keys == %w[amount code] }
  sku = model["attributes"].find { _1["name"] == "sku" }
  previous = sku.fetch("reads")
  sku["reads"] = "::Money?"
  partial = run.call
  raise unless partial.all? { _1[:fields].keys == ["amount"] && _1[:fields]["amount"][:on_lookup] == "::Integer?" }
  raise if partial.any? { _1.key?(:result) || _1[:verified] }
  raise unless original.all? { _1[:fields]["code"][:reader]["reads"] == previous }
  fetch = lambda { |name,calls=rows,text=src| BatchProjection.fetch(text,name,schema,"line_items",model,calls,boot,boot) }
  raise unless fetch.call(:second_amount)[:result] == "::Integer?"
  raise if fetch.call(:first_code)
  raise if fetch.call(:second_amount,rows,src.sub("fetch(:amount)", "fetch(:code)"))
  raise if fetch.call(:second_amount,rows.reject { _1[:name] == "indexed" })
  missing = run.call(rows.reject { _1[:name] == "sku" })
  raise unless missing.all? { _1[:fields].empty? }
  raise unless run.call(rows,src.gsub("each_with_object({})","each_with_object(external)")).count { _1[:fields].any? } == 1
  sku["reads"] = previous
  raise unless fetch.call(:first_code)[:result] == "::String?"
  raise unless original == run.call
  model["primary_key"] = "other"
  raise unless run.call.all? { _1[:fields].empty? }
  [original,partial,missing]
end
raise unless traces.uniq.one?
puts "6 -> 3 -> 0 -> 6 conditional field projections"
