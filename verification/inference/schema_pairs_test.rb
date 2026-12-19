# frozen_string_literal: true
require_relative "schema_pairs"
src = File.read(ARGV.pop)
stats,records,rows,models = TailComposition.inventory(*ARGV)
schema = SchemaPairs.schema(src)
bindings = models.to_h { |m| [m,m.gsub(/([a-z])([A-Z])/,'\1_\2').downcase.sub(/y$/,"ie")+"s"] }
facts,blocks,seeds = SchemaPairs.solve(rows,bindings,schema)
p [facts.size,blocks.size,seeds.keys]
p blocks.map { _1[:params] }
p seeds.values.map { _1[:types] }
raise unless facts.size == 8 && blocks.sum { _1[:params].size } == 10 && seeds.size == 1
raise unless seeds.values.first[:types] == ["::Hash[::String, ::Float]"]
raise unless SchemaPairs.solve(rows,{},schema).all?(&:empty?)
edited = src.sub('t.float "weight", null: false','t.float "weight"')
nullable = SchemaPairs.solve(rows,bindings,SchemaPairs.schema(edited)).last
raise unless nullable.values.first[:types] == ["::Hash[::String, (::Float | nil)]"]
