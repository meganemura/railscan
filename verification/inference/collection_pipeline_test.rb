# frozen_string_literal: true
require_relative "collection_pipeline"
raise unless ARGV.size == 2
pairs = ARGV.each_with_index.map do |file,index|
  a,b,c = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  src = a.fetch("source")
  rows = b["after"]["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |text=src,calls=rows|
    CollectionPipeline.solve(text,"Order",a["model"],calls,a["boot"])
  end
  facts = run.call
  common = [:grouped,:first_group]
  raise unless facts.keys == (index.zero? ? common+[:compact_groups,:group_total] : common)
  raise unless run.call(src,rows.reject { _1[:name] == "compact" }).keys == common
  raise unless run.call(src,rows.reject { _1[:name] == "sku" }).empty?
  raise unless run.call(src.sub("grouped(details).compact","compact_groups(details).compact")).keys == common
  raise unless run.call(src.sub("compact_groups(details).sum","grouped(details).sum"))[:group_total].nil?
  raise if run.call(src.sub("grouped(details).first","grouped(external).first"))[:first_group]
  raise unless c["facts"].keys.sort == facts.keys.map(&:to_s).sort
  raise unless c["input"].scan(/untyped details/).size == a["raw"].scan(/untyped details/).size
  snapshots = [a["before"],b["after"],c["final"]]
  raise unless snapshots.all? { _1["failed"].empty? && _1["diagnostics"] == snapshots.first["diagnostics"] }
  results = snapshots.map { |s| s["results"].map { _1.values_at("line","name","body") } }
  calls = snapshots.map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  lines = index.zero? ? [67,72,73] : [67,73]
  raise unless calls.last-calls[1] == lines.map { [_1,"succ","typed",["::Integer#succ"]] }
  raise unless calls[1]-calls.last == lines.map { [_1,"succ","untyped",[]] }
  raise unless (results.last-results[1]).map(&:first) == lines && (results[1]-results.last).all? { _1.last == "untyped" }
  raise unless snapshots.all? { _1["calls"].size == 79 }
  p [results.map { |rs| rs.count { |line,_,t| line >= 34 && !t.include?("untyped") } },calls.map { |cs| cs.count { _1[2] == "typed" } }]
  p [results.last-results[1],calls.last-calls[1]]
  [src,a["boot"],results,calls]
end
left,right = pairs
raise unless left.take(2) == right.take(2)
raise unless left[2].take(2) == right[2].take(2)
raise unless left[2].last-right[2].last == [[72,"group_offset","::Integer"]]
raise unless right[2].last-left[2].last == [[72,"group_offset","untyped"]]
left.last.zip(right.last).each_with_index do |(scarp,steep),i|
  expected = [[27,"compact","typed",["::Array#compact"]],[70,"compact","typed",["::Array#compact"]]]
  expected << [72,"succ","typed",["::Integer#succ"]] if i == 2
  raise unless scarp-steep == expected
  raise unless steep-scarp == expected.map { |l,n,_,_| [l,n,n=="succ" ? "untyped" : "unknown",[]] }
end
