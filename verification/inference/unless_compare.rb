# frozen_string_literal: true
require "json"
require "prism"
raise unless ARGV.size == 4
pairs = ARGV.each_slice(2).map do |paths|
  runs = paths.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) } }
  raise unless runs.map { _1.take(2) }.uniq.one?
  base = runs.first.first
  defs = Prism.parse(base.fetch("source")).value.statements.body.last.body.body.grep(Prism::DefNode)
  args = defs.flat_map { _1.parameters&.requireds.to_a }
  fields = defs.flat_map { _1.body.body.grep(Prism::InstanceVariableWriteNode) }.map(&:name).uniq
  rows = runs.map do |a,b,c|
    s = c["after"]
    raise unless s["failed"].empty? && s["diagnostics"] == a["before"]["diagnostics"]
    calls = s["calls"].map { _1.values_at("line","name","kind","reached") }.sort
    results = s["results"].map { _1.values_at("line","name","body") }.sort
    rbs = c["candidate"]
    storage = fields.count { |f| rbs.lines.any? { _1.start_with?("  #{f}:") && !_1.include?("untyped") } }
    inputs = returns = 0
    completeness = Hash.new(0)
    defs.each do |fn|
      hits = results.select { _1[1] == fn.name.to_s }
      raise unless hits.one?
      count = hits.first.last == "untyped" ? 0 : 1
      returns += count
      if (param = c.dig("proof",fn.name.to_s,"parameter"))
        raise unless rbs.include?("[Result] (Result #{param})")
        count += 1
        inputs += 1
      end
      completeness[count.zero? ? :open : count == fn.parameters&.requireds.to_a.size+1 ? :full : :partial] += 1
    end
    p [[returns,defs.size],[inputs,args.size],[storage,fields.size],completeness,calls.count { _1[2]=="typed" },calls.size]
    [results,calls,rbs]
  end
  (old,x),(now,y) = rows
  raise unless old-now == [[222,"maybe_written","(::String | false)"],[223,"missing_write","(nil | false)"],[224,"stored_length","untyped"],[239,"absent_counter","(nil | ::Integer)"],[240,"bump_counter","untyped"]]
  raise unless now-old == [[222,"maybe_written","::String"],[223,"missing_write","false"],[224,"stored_length","::Integer"],[239,"absent_counter","nil"],[240,"bump_counter","::Integer"]]
  raise unless x-y == [[224,"length","untyped",[]],[240,"succ","untyped",[]]]
  raise unless y-x == [[224,"length","typed",["::String#length"]],[240,"succ","typed",["::Integer#succ"]]]
  p [old-now,now-old,x-y,y-x]
  rows
end
raise unless pairs.uniq.one?
