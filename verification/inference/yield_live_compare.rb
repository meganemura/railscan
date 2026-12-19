# frozen_string_literal: true
require "json"
variant = ARGV.shift
raise "two logs" unless ARGV.size == 2
def decode(row)
  inputs = {}
  lines = row.fetch("text")
  entries = lines.map do |line|
    key = line[/def (\w+):/,1] || line[/(@saved|@key):/,1] or raise "member"
    key = "child.#{key}" if line.start_with?("child ")
    type = line.split(key.start_with?("@") ? ": " : " -> ").last.strip
    inputs["#{key}.key"] = $1 if line =~ /: \(([^()]+) key\)/
    [key,type]
  end
  raise "duplicate" unless entries.to_h.size == entries.size
  entries.to_h.merge(inputs).reject { |_,t| t.include?("untyped") }
end
runs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  raise "boot" unless rows.map { _1.fetch("boot") }.uniq.one?
  arms,proofs = rows.partition { _1.key?("text") }
  raise "withdrawal" unless arms.size == 3 && arms.first == arms.last
  [arms,proofs.sort_by { _1.fetch("name") }]
end
raise "different checkers" unless runs.uniq.one?
arms,proofs = runs.first
base,after = arms.take(2).map { decode(_1) }
raise "lost" unless base.all? { |k,v| after[k] == v }
expected = case variant
when "live","prefix","prefix_base","closed","env","nullable","literal","guard_env"
  {"title"=>"::String","count"=>"::Integer","forward"=>"::String","remember"=>"::String",
   "@saved"=>"::String | nil","saved"=>"(::String | nil)"}
when "receiver" then {"count"=>"::Integer"}
when "exit" then {}
else raise variant
end
expected.merge!("keyed"=>"::String","keyed_count"=>"::Integer") if %w[prefix closed env nullable literal guard_env].include?(variant)
expected["held"] = "(::String | nil)" if %w[nullable guard_env].include?(variant)
if %w[literal guard_env].include?(variant)
  expected["held"] = "::String" if variant == "literal"
  proof = proofs.find { _1.fetch("name") == "held" }
  raise "guard" unless proof.fetch("skipped") == (variant == "literal" ? 0 : nil)
end
raise "delta #{after}" unless after.except(*base.keys) == expected
raise "projection" unless proofs.to_h { [_1.fetch("name"),_1.fetch("type")] } == expected.slice("count","title","keyed","keyed_count","held")
raise "unknown" unless (after.keys & %w[other empty visit fallthrough with_key]).empty?
total = case variant
when "receiver" then 11
when "prefix","prefix_base","closed","env","nullable","literal","guard_env"
  raise "method count" unless arms.all? { _1.fetch("text").grep(/def /).size == 15 }
  if %w[closed env].include?(variant)
    raise "inputs" unless base == {"name"=>"::String","key"=>"(::String | nil)","@key"=>"::String | nil",
      "with_key.key"=>(variant == "env" ? "::String | nil" : "::String"),"fallthrough.key"=>"::String"}
  else
    raise "public" unless base == {"name"=>"::String"}
  end
  arms.each do |arm|
    next if %w[closed env].include?(variant)
    %w[with_key fallthrough].each do |name|
      raise "input" unless arm.fetch("text").any? { _1.include?("def #{name}: (untyped key)") }
    end
  end
  19
else 10
end
puts JSON.generate(boot:arms.first["boot"],total:,before:base.size,after:after.size,typed:after)
