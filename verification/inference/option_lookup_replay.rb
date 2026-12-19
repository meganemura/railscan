require_relative "option_lookup"
require_relative "option_phase_case"
require "json"
builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
source = OptionPhaseCase::SOURCE
ARGV.each do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1,symbolize_names:true) }
  inputs = rows.filter_map { _1.dig(:proof,:edge) }.select { _1[:literal_unchanged] }
  boot = rows.first.dig(:facts,:boot)
  calls = rows.find { _1[:stage] == "base" }.fetch(:calls)
  news = calls.select { _1[:name] == "new" && _1[:reached] == ["::Filters.new"] }
  entries = news.map { _1[:line] }
  raise unless entries.size == 2 && entries.uniq == entries
  blocked = calls.reject { _1[:kind] == "typed" }
  resolved = {bucket:"bucket",ordering:"sort"}.map do |field,key|
    contexts = inputs.to_h do |input|
      line = source.byteslice(0,input[:start]).count("\n")+1
      edge = input.merge(inspect_field:field,stable:[0,key])
      [line,OptionLookup.prove(source,boot,edge,builder)]
    end
    raise if OptionLookup.aggregate(contexts,entries,closed:false)
    summary = OptionLookup.aggregate(contexts,entries,closed:true) or raise
    proof = contexts.values.find { _1[:reached] }
    raise unless blocked.one? { _1[:line] == proof[:line] && _1[:name] == "to_sym" }
    puts JSON.generate(summary)
    proof[:line]
  end
  raise unless resolved.sort == blocked.map { _1[:line] }.sort
end
