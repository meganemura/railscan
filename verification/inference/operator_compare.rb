# frozen_string_literal: true
require "json"
raise "two logs" unless ARGV.size == 2
pair = ARGV.map { |file| File.readlines(file).grep(/^[{\[]/).map { JSON.parse(_1) } }
raise "different checkers" unless pair.uniq.one?
rows,proofs,base,typed,noted = pair.first
raise "slots" unless rows.size == 3 && rows.count { _1["type"] } == 1
if ENV["OVERRIDE"]
  raise unless proofs.empty? && base == typed && typed == noted
else
  raise unless proofs.size == 2 && proofs.all? { _1["result"] == "::Token" }
  raise unless [base,typed,noted].map { _1["diagnostics"].size } == [2,1,0]
  raise unless typed["rbs"] == noted["rbs"] && noted["types"].values == ["::Token"] * 3
end
puts JSON.generate(before:1,after:1+proofs.size,explicit_def_slots:5,generated_aliases:proofs.size)
