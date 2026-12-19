#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
app=$(realpath "$1/appcopy")
out=$(realpath -m "$2")
bundle exec ruby "$dir/block_writes.rb" "$app" "$1/two" "$out"
for checker in scarp steep;do
  NOTED=1 SIGFACTORY_CHECKER=$checker bundle exec ruby -Ilib "$dir/flow_audit.rb" "$app" "$out/$checker.json" "$out/sig"
done
bundle exec ruby -r"$dir/block_writes.rb" - "$app" "$1/two" "$out" <<'RB'
app,src,out = ARGV
reports = %w[scarp steep].map do |checker|
  a,b = [src,out].map { JSON.parse(File.read("#{_1}/#{checker}.json")).last }
  raise unless a["sources"] == b["sources"] && a["calls"] == b["calls"] && b["entries"].empty?
  changes = a["expressions"].zip(b["expressions"]).reject { |x,y| x == y }
  raise unless changes.size == 1 && changes.first.first.first == "open" && changes.first.last[1] == "::Array[::Integer]"
  a
end
r = Inventory.measure(app,"#{src}/sig").find { _1[:key] == ["::ColumnViews",:instance,:notes] }
raise unless tuple_query(r,reports).last.first == "::Array#map"
reports.permutation.each do |first,other|
  hit = map_hits(other,r[:path],single(r)).fetch(0)
  [other["calls"]-[hit],other["calls"]+[hit],(other["calls"]-[hit])+[[hit.first,"typed",["::Other#map"]]]].each do |calls|
    altered = other.merge("calls"=>calls)
    [[first,altered],[altered,first]].each { |pair| raise if tuple_query(r,pair).last.first }
  end
end
{"x = 1; y = x; x = 's'; y"=>"::Array[::Integer]","x = y; x"=>nil,
 "x = 1 if y; x"=>nil,"x = 1; x = y; x"=>nil,"x = nil; x"=>"::Array[nil]"}.each do |body,expected|
  node = Prism.parse("a.map { |x,y| #{body} }").value.statements.body.first
  raise unless block_exit(node.block)&.fetch(:result) == expected
end
RB
