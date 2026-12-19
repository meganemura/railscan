# frozen_string_literal: true
require_relative "batch_context"
runs = ARGV.map do |file|
  a,_,_,_,_,f,g = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  extract = lambda do |src,edges=rows|
    methods = Prism.parse(src).value.statements.body[-2].body.body.grep(Prism::DefNode)
    methods.filter_map { BatchContext.specialize(_1,methods,a["model"],a["boot"],edges) }
  end
  src = a.fetch("source")
  raise unless extract.call(src).size == 3
  ["[]","[nil]","[1, external]","[*ids]","ids"].each do |arg|
    raise unless extract.call(src.sub("indexed([2])","indexed(#{arg})")).size == 2
  end
  raise unless extract.call(src,rows.reject { _1[:name] == "indexed" }).size == 2
  raise unless g
  scopes = g.fetch("contexts")
  raise unless scopes.size == 3 && scopes.all? { _1["fact"]["boot"] == a["boot"] && !_1["verified"] }
  results = [f.fetch("fourth"),g.fetch("scoped")]
  raise unless results.all? { _1["failed"].empty? }
  raise unless results.map { _1["diagnostics"] }.uniq.one?
  calls = results.map do |r|
    r["calls"].select { _1["line"].between?(26,49) }.map { _1.values_at("line","name","kind","reached") }
  end
  raise unless calls.first.size == 21 && calls.last.size == 21
  raise unless calls.first-calls.last == [34,44].map { [_1,"empty?","untyped",[]] }
  raise unless calls.last-calls.first == [34,44].map { [_1,"empty?","typed",["::Array#empty?"]] }
  p [calls.first.size,calls.first-calls.last,calls.last-calls.first]
  [scopes,calls]
end
raise unless runs.uniq.one?
