# frozen_string_literal: true
require "json"

observations = ARGV.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) } }
raise "need both checkers" unless observations.size == 2 && observations.first == observations.last
relation, base, *rounds, public_result = observations.first
raise unless [base,*rounds,public_result].all? { _1.fetch("diagnostics").empty? }
names = base.fetch("client").scan(/def (\w+):/).flatten
if ENV["ABSENT"]
  raise unless relation.fetch("proofs").values.map { _1.fetch("kind") } == %w[absent absent]
  raise unless base.fetch("client") == public_result.fetch("public_client")
  puts "Both missing-key paths held."
  exit
end
raise unless rounds.size == names.size / 2 + 1
raise unless relation.fetch("getters") == {"id"=>"code","data"=>"value"}
raise unless base.fetch("candidate").include?("@fields: ::Hash[untyped, untyped]")
raise unless rounds.last.fetch("bodies").values_at("id","data") == %w[Value0 Value1]
before, shadow, after = [base.fetch("client"),rounds.last.fetch("client"),public_result.fetch("public_client")].map do |rbs|
  rbs.scan(/def (\w+): .* -> (.*)$/).to_h
end
raise unless before.keys == shadow.keys && before.keys == after.keys
raise unless after == shadow.transform_values { _1.sub(/\[.*\]/,"") }
targets = names.include?("left") ? %w[left right] : %w[first second]
raise unless targets.map { before.fetch(_1) } == %w[untyped untyped]
raise unless targets.map { after.fetch(_1) } == %w[::String ::Integer]
if names.include?("left")
  raise unless shadow.values_at("first","second") == ["::Cell[::Integer, ::String]","::Cell[::String, ::Integer]"]
end
puts JSON.generate(before:,shadow:,after:,rounds:rounds.size)
