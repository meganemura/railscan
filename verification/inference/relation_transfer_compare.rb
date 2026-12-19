# frozen_string_literal: true
require "json"
require "rbs"

logs = ARGV.map { |f| File.readlines(f).grep(/^\{/).map { JSON.parse(_1) } }
raise unless logs.size == 2
logs.each do |rows|
  stages = rows.select { _1["stage"] || _1["kind"] }
  before,final = stages.first,stages.last
  raise unless stages.all? { _1.fetch("failed").empty? && _1.fetch("diagnostics").empty? }
  sites = stages.map { _1.fetch("calls").map { |c| c.values_at("path","line","name","kind") }.sort }
  raise unless sites.map { _1.map { |c| c.take(3) } }.uniq.size == 1
  raise unless (sites.first.select { _1.last == "typed" } - sites.last).empty?
  witness = rows.find { _1.key?("before") }
  raise unless witness.fetch("before").scan(/ -> untyped$/).size == (ENV["RELAY"] ? 7 : ENV["EXTERNAL"] ? 6 : 5)
  raise unless before.fetch("text").size == 7 && before.fetch("text").all? { _1.include?(" -> untyped\n") || _1.end_with?(" -> ::Array[untyped]\n") }
  client = stages.find { _1["stage"] == "client" }
  raise unless client.fetch("text").none? { _1.split(" -> ").last.include?("untyped") }
  if ENV["SELF_RESULT"]
    raise unless before.fetch("declarations").any? { _1.match?(/def prepare: .* -> untyped$/) }
    raise unless client.fetch("declarations").any? { _1.match?(/def prepare: .* -> self$/) }
  end
  projected = final.fetch("candidate")
  RBS::Parser.parse_signature(projected)
  raise unless final.fetch("iteration") == 1
  raise unless projected.match?(/def topic: .* -> \(::Topic \| nil\)$/)
  raise unless projected.match?(/def draft: .* -> \(::Alert \| nil\)$/)
  if ENV["EXTERNAL"]
    raise if witness["link"] || projected.include?("@current:")
    raise unless final["kind"] == (ENV["RELAY"] ? "relay" : "open") && projected.include?("def stash: [Stored] (Stored value)")
    raise unless projected.scan(/def (chosen|chosen_id): .* -> untyped$/).size == 2
    if ENV["RELAY"]
      raise unless projected.scan(/def (external|forward): \[Stored\] \(Stored \w+\) .* -> Stored$/).size == 2
      raise unless stages.find { _1["kind"] == "open" }.fetch("candidate").scan(/def (external|forward): .* -> untyped$/).size == 2
    else
      raise unless projected.match?(/def external: .* -> untyped$/)
    end
    raise unless stages.find { _1["kind"] == "withdraw" }.fetch("candidate") == witness.fetch("before")
  else
    raise unless witness.fetch("link").fetch("edges").size == 2
    domain = "(::Alert | ::Topic | nil)"
    raise unless projected.include?("@current: #{domain}") && projected.include?("[Stored < #{domain}]")
    raise unless projected.match?(/def chosen_id: .* -> \(::Integer \| nil\)$/)
    broad = stages.select { _1["kind"] == "union" }.last
    raise unless broad["bodies"].values_at("topic","draft") == [domain,domain]
  end
  puts JSON.generate(kind:final["kind"],calls:sites.values_at(0,-1).map { _1.map(&:last).tally })
end
raise unless logs.map { |rows| rows.map { _1.slice("proofs","text","link","candidate","diagnostics") } }.uniq.size == 1
