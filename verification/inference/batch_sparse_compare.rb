# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
runs = ARGV.map do |path|
  a,b = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  baseline = a.fetch("before")
  raise unless baseline["failed"].empty?
  bodies = ->(s) { s["results"].map { _1.values_at("line","name","body") }.sort }
  calls = ->(s) { s["calls"].map { _1.values_at("line","name","kind","reached") }.sort }
  reports = b.fetch("results").map do |probe|
    current = probe.fetch("after")
    raise unless current["failed"].empty? && current["diagnostics"] == baseline["diagnostics"]
    name,method,target = case probe["column"]
    when "sku" then ["second_amount","next_amount","::Integer#succ"]
    when "quantity" then ["first_code","code_length","::String#length"]
    else raise
    end
    raise unless probe["proofs"].keys == [name] && probe["proofs"][name]["boot"] == a["boot"]
    delta = bodies[current]-bodies[baseline]
    raise delta.inspect unless delta.one? && delta.first.drop(1) == [method,"(::Integer | nil)"]
    line = delta.first.first
    raise unless bodies[baseline]-bodies[current] == [[line,method,"untyped"]]
    message = target.split("#").last
    raise unless calls[current]-calls[baseline] == [[line,message,"typed",[target]]]
    raise unless calls[baseline]-calls[current] == [[line,message,"untyped",[]]]
    p [name,delta,calls[current].size,calls[current].count { _1[2]=="typed" },baseline["diagnostics"].size]
    [probe["input"],bodies[current],calls[current]]
  end
  [a["source"],a["boot"],reports]
end
raise unless runs.uniq.one?
