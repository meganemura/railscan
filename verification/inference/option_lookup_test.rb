require_relative "option_lookup"
require_relative "option_phase_case"
source = OptionPhaseCase::SOURCE
builder = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
ast = Prism.parse(source).value
entries = [:bucket,:ordering]
edges = entries.to_h do |name|
  node = ast.breadth_first_search { |n| Prism::CallNode === n && n.name == name }
  [name,{boot:"test",sha:Digest::SHA256.hexdigest(source),start:node.location.start_offset,end:node.location.end_offset,
    targets:["Class#new","Filters#initialize","Filters##{name}"],reader:2,owner:"Filters",intrinsics:true,
    only_write:true,exact:true,stable:[0,name == :bucket ? "bucket" : "sort"],origin:"literal",
    lookup_id:"Hash#[]",literal_unchanged:true}]
end
entries.each do |name|
  rows = edges.to_h do |entry,edge|
    # The indexed constructor receives each argument, even when the
    # client subsequently reads a different field.
    target = edges.fetch(name)
    effective = edge.merge(stable:target[:stable],inspect_field:name)
    [entry,OptionLookup.prove(source,"test",effective,builder)]
  end
  raise unless rows[name][:reached] && rows.values.count { _1 && _1[:reached] } == 1
  raise unless OptionLookup.aggregate(rows,entries,closed:true)
  raise if OptionLookup.aggregate(rows,entries,closed:false)
  raise if OptionLookup.aggregate(rows.except(name),entries,closed:true)
  raise if OptionLookup.aggregate(rows.merge(name=>nil),entries,closed:true)
  raise if OptionLookup.prove(source,"test",edges[name].merge(literal_unchanged:false),builder)
end
