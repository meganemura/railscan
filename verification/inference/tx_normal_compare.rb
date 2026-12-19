# frozen_string_literal: true
require "json"
require_relative "tx_normal"
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a,b,c = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  snapshots = [a.fetch("before"),b.fetch("mid"),c.fetch("after")]
  raise unless snapshots.all? { _1.fetch("failed").empty? }
  raise unless snapshots.map { _1.fetch("diagnostics") }.uniq.one?
  calls = snapshots.map { |s| s.fetch("calls").map { _1.values_at("line","name","kind","reached") }.sort }
  raise unless calls.uniq.one?
  raise unless c.fetch("proof").values.all? { _1.fetch("boot") == a.fetch("boot") }
  names = %w[branch cancel count_or_cancel erase external refresh]
  names += %w[text_value default_value] if ENV["TX_CLIENTS"]
  names += %w[walking stopping leaving] if ENV["TX_NESTED"]
  names += %w[finished skipped] if ENV["TX_FINAL"]
  names += %w[batches transferred] if ENV["TX_JOIN"]
  names += %w[chosen picked] if ENV["TX_YIELD"]
  names += %w[rate expiry custom_code] if ENV["TX_ATTRIBUTE"]
  names += %w[store_rate store_choice selection store_unresolved replace_pending pending] if ENV["TX_FIELD"]
  names += %w[remember record_rate record_text stale] if ENV["TX_POST"]
  names += %w[use_text use_rate use_stale use_number] if ENV["TX_CONSUMERS"]
  bodies = snapshots.map { |s| s.fetch("results").select { names.include?(_1["name"]) }.to_h { [_1["name"],_1["body"]] } }
  raise unless bodies.first.keys.sort == names.sort && bodies.first.values.uniq == ["untyped"] && bodies.first == bodies[1]
  open_names = ENV["TX_POLY"] ? [] : ["external"]
  open_names << "custom_code" if ENV["TX_ATTRIBUTE"]
  open_names.delete("custom_code") if ENV["TX_CAST"]
  open_names += %w[replace_pending pending] if ENV["TX_FIELD"]
  if ENV["TX_IDENTITY"]
    open_names.delete("replace_pending")
    raise unless c.dig("proof","replace_pending","parameter") == "raw"
    raise unless c["candidate"].include?("def replace_pending: [Result] (Result raw)")
  end
  open_names += %w[remember record_rate record_text stale] if ENV["TX_POST"]
  open_names += %w[use_text use_rate use_stale use_number] if ENV["TX_CONSUMERS"] && !ENV["TX_EFFECT"]
  raise unless bodies.last.select { _2 == "untyped" }.keys.sort == open_names.sort
  if ENV["TX_POLY"]
    raise unless c.dig("proof","external","parameter") == "raw" && c.fetch("candidate").include?("def external: [Result] (Result raw)")
  end
  if ENV["TX_CLIENTS"]
    raise unless bodies.last.values_at("text_value","default_value") == ["(::Integer | nil | ::String)","(::Integer | nil)"]
  end
  if ENV["TX_NESTED"]
    raise unless bodies.last.values_at("walking","stopping","leaving") == ["(::Integer | nil | false)","(::Integer | nil)","(::Integer | nil | ::String)"]
  end
  if ENV["TX_FINAL"]
    raise unless bodies.last.values_at("finished","skipped") == ["(::Array[::Integer] | nil | ::Symbol)","(::Array[::String] | nil)"]
  end
  if ENV["TX_JOIN"]
    raise unless bodies.last.values_at("batches","transferred") == ["(::Array[::Coupon] | nil)"] * 2
  end
  if ENV["TX_YIELD"]
    raise unless bodies.last.values_at("chosen","picked") == ["(::Array[::Coupon] | nil | ::Coupon)"] * 2
    %w[chosen picked].zip(%w[it record]).each do |name,slot|
      raise unless c.dig("proof",name,"deps",2,"yielded") == {"slot"=>slot,"type"=>"::Coupon"}
    end
  end
  if ENV["TX_ATTRIBUTE"]
    raise unless bodies.last.values_at("rate","expiry") == ["(::Array[::Coupon] | nil | ::Integer)","(::Array[::Coupon] | nil | ::Date)"]
    if ENV["TX_CAST"]
      raise unless bodies.last["custom_code"] == "(::Array[::Coupon] | nil | ::String)"
    else
      raise if c["proof"].key?("custom_code")
    end
  end
  if ENV["TX_FIELD"]
    raise unless c.dig("proof","selection","round") == 3
    raise unless c.dig("proof","selection","deps",0,"writers").size == 2
    raise unless c["candidate"].include?("@selection: (::Array[::Coupon] | nil | ::Integer | ::Coupon)")
    raise if c["candidate"].include?("@pending:")
  end
  if ENV["TX_EFFECT"]
    raise unless %w[remember record_rate record_text stale].map { |n| c.dig("proof",n,"normal") } == [["Result"],["::Array[::Coupon]","nil","::Integer"],["::String"],["::Array[::Coupon]","nil","::Integer"]]
    raise unless c.dig("proof","remember","parameter") == "raw"
    raise unless c.dig("proof","stale","parameter").nil?
    if ENV["TX_CONSUMERS"]
      rate = "(::Array[::Coupon] | nil | ::Integer)"
      raise unless bodies.last.values_at("use_text","use_rate","use_stale","use_number") == ["::String",rate,rate,"::Integer"]
    end
  end
  raise unless c.dig("proof","count_or_cancel","round") == 2
  puts JSON.generate(typed:calls.first.count { _1[2]=="typed" },total:calls.first.size,diagnostics:snapshots.first["diagnostics"].size)
  [a["source"],a["raw"],c["candidate"],bodies,calls.first,c["proof"].transform_values { _1.except("boot") }]
end
raise unless runs.uniq.one?
if ENV["TX_DISPATCH"]
  observations = ARGV.map do |file|
    lines = File.readlines(file).grep(/^TX_DISPATCH /)
    raise unless lines.one?
    JSON.parse(lines.first.delete_prefix("TX_DISPATCH "))
  end
  raise unless observations.uniq.one?
  readers = observations.first
  raise unless readers.map { _1["name"] } == %w[percent expires_on code]
  raise unless readers.all? do |row|
    row["loaded"] && row["receiver"] == "Coupon" && row["owner"] == "Coupon::GeneratedAttributeMethods" &&
      row["original"] == row["name"] && row["source"].first.end_with?("/active_model/attribute_methods.rb")
  end
  raise unless readers.map { _1["result"] } == %w[Integer NilClass String]
end
