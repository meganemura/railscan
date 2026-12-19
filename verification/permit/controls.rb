# frozen_string_literal: true

# Negative controls from 1524 cb676250. This reader cannot issue facts.
require "digest"
require_relative "check"

raw = File.binread(File.join(__dir__, "shop_controls.json"))
raise "unexpected fixture" unless Digest::SHA256.hexdigest(raw) == "d73b1c07b728ca38987216a2a056d9cece48d177d0a2c457b157fbec4f9771fd"
baseline = JSON.parse(raw, allow_duplicate_key: false)
keys = baseline.fetch("required")
raise "duplicate keys" unless keys.size == 12 && keys.uniq == keys
input = ARGV.empty? ? baseline : JSON.parse(File.binread(ARGV.fetch(0)), allow_duplicate_key: false)
raise "changed demand" unless input.fetch("required") == keys && input.fetch("scope") == "shop_controls"
rows = input.fetch("rows")
ids = rows.map { |r| keys.index(r.fetch_values("source_sha256", "root", "entry", "branch")) }
raise "unknown or duplicate paths" if ids.include?(nil) || ids.uniq != ids
raise "expected incomplete controls" unless input.fetch("complete") == false && !input.fetch("pending").empty?
lines = ["open Permit.Controls", "def needed : List Nat := #{keys.each_index.to_a}"]
terms = rows.zip(ids).map do |r, i|
  raise "not a negative control" unless r.fetch("certified") == false
  clear = r.fetch("decision") == "accept" && r.fetch("reasons").empty?
  symbol = r.fetch("arguments") == ["symbol:x"]
  "⟨#{i}, false, #{clear}, #{symbol}⟩"
end
lines << "def actual : List Observation := [#{terms.join(', ')}]"
lines << "example : accounted needed actual = true := by decide +kernel"
lines << "example : gate false #{input.fetch('pending').size} needed actual = false := by decide +kernel"
lines << "example : gate true 0 needed actual = false := by decide +kernel"
ids.each do |id|
  lines << "example : accounted needed (actual.filter (fun r => r.key != #{id})) = false := by decide +kernel"
  lines << "example : gate true 0 [#{id}] (actual.filter (fun r => r.key == #{id})) = false := by decide +kernel"
end
PermitCheck.check(lines)
p decisions: rows.map { _1.fetch("decision") }.tally, deleted: ids.size, accepted: 0
