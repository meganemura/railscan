# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
load_run = lambda do |name,expected|
  rows = JSON.parse(File.read("#{dir}/#{name}/positions.json"))
  raise name unless rows.size == 136 && rows.count { _1["kind"] == "input" } == 55
  raise name unless rows.count { _1["status"] == "baseline" } == 24
  raise name unless rows.count { _1["status"] != "open" } == expected
  rows.to_h { [_1.fetch("id"),_1.fetch("to")] }
end
public_view = load_run.call("public",127)
direct = load_run.call("direct",136)
raise unless direct == load_run.call("unmatched",136)
diff = ->(a,b) { raise unless a.keys == b.keys; a.keys.select { a[_1] != b[_1] } }
changes = diff.call(public_view,direct)
raise unless changes.size == 9 && changes.all? { public_view[_1] == "void" }
raise unless diff.call(direct,load_run.call("off",129)).size == 7
missing = diff.call(public_view,load_run.call("no-sum",126))
raise unless missing.one? && public_view[missing.first] == "::Money | 0"
base,pub,body,raw = File.readlines("#{dir}/comparison.jsonl").map { JSON.parse(_1).sort }
raise unless base == pub && pub == body
raise unless (raw-base).size == 2 && (base-raw).empty? && (raw-base).all? { _1.include?("void") && _1.include?("nil") }
puts "Aligned 136 slots, 9 direct results, 7+1 withdrawals. Diagnostics #{base.size}, #{pub.size}, #{body.size}, #{raw.size}."
