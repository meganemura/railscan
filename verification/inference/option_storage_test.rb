require_relative "option_storage"
builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
source = OptionPhaseCase::SOURCE
ARGV.each do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1,symbolize_names:true) }
  inputs = rows.filter_map { _1.dig(:proof,:edge) }.select { _1[:literal_unchanged] }
  boot = rows.first.dig(:facts,:boot)
  sites = inputs.map { _1[:start] }
  join = ->(edges,closed) { OptionStorage.join(source,boot,edges,sites,builder,closed:) }
  raise unless join.call(inputs,false).empty?
  raise unless join.call(inputs.take(1),true).empty?
  raise unless join.call([inputs.first]*2,true).empty?
  raise unless join.call([inputs.first,inputs.last.merge(boot:"unknown")],true).empty?
  result = join.call(inputs,true)
  raw = rows.first[:raw]
  raise unless OptionStorage.emit(raw,result,boot:,source:)
  puts OptionStorage.generic(raw,result,boot:,source:) || raise
  raise if OptionStorage.emit(raw,result,boot:"stale",source:)
  raise if OptionStorage.emit(raw,result,boot:,source:source+"\n")
  raise if OptionStorage.emit(raw.sub("Filters","Other"),result,boot:,source:)
  p result.transform_values { _1[:type] }
  raise unless result.transform_values { _1[:type] } == {:@bucket=>"(:articles | :notes | nil)",:@ordering=>"(:age | :votes | nil)"}
end
raise if ARGV.empty?
