# frozen_string_literal: true
require_relative "batch_replay"
schema = File.read(ARGV.shift)
runs = ARGV.map do |path|
  a = JSON.parse(File.foreach(path).find { _1.start_with?("{") })
  src,model,boot = a.values_at("source","model","boot")
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  replay = lambda do |calls=rows,id=boot|
    BatchReplay.check(src,schema,"line_items",model,boot,calls,id)
  end
  results = replay.call
  raise results.map { _1[:problems] }.inspect unless results.size == 3 && results.all? { _1[:conditional] }
  raise if replay.call(rows,"0"*64)
  raise unless replay.call(rows.reject { _1[:line] == 30 || _1[:name] == "find_each" }).count { _1[:conditional] } == 2
  model["primary_key"] = "other"
  raise if replay.call.any? { _1[:conditional] }
  model["primary_key"] = "id"
  model["attributes"].find { _1["name"] == "sku" }["reads"] = "::Money?"
  raise if replay.call.any? { _1[:conditional] }
  results
end
raise unless runs.uniq.one?
