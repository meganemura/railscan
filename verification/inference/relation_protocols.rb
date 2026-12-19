# frozen_string_literal: true
require_relative "relation_summaries"
app,input,attrs,base,out = ARGV
Dir.mkdir(out)
dest = "#{out}/sig"
FileUtils.cp_r(base,dest)
FileUtils.cp("#{base}/../contexts.json",out)
engine = RelationSummaries.new(app,JSON.parse(File.read(input)).first,attrs)
rows = Inventory.measure(app,base)
summaries = engine.summarize(rows)
interfaces = {}
edits = Hash.new { |h,k| h[k] = [] }
ledger = []
rows.each do |row|
  next unless row[:types] == ["untyped","untyped"] && row[:key][1] == :singleton
  operation,steps = summaries["#{row[:key].first}.#{row[:key].last}"]
  next unless operation
  args = operation.arguments&.arguments || []
  next unless args.empty? || args.first.unescaped.match?(/\A[a-z_]\w*\z/)
  argument = args.empty? ? "" : ":#{args.first.unescaped}"
  contract = "def #{operation.name}: (#{argument}) -> T"
  interface = interfaces[contract] ||= "::_ConditionalQuery#{Digest::SHA256.hexdigest(contract)[0,12]}"
  member = row[:member]
  method = member.overloads.first.method_type
  next unless method.type_params.empty? && method.type.required_positionals.one?
  original = method.location.source
  loc = method.location
  text = original.dup
  [[method.type.return_type.location,"T"],[method.type.required_positionals.first.type.location,"#{interface}[T]"]].each do |position,type|
    raise unless position.source == "untyped"
    text[(position.start_pos-loc.start_pos)...(position.end_pos-loc.start_pos)] = type
  end
  replacement = "[T] #{text}"
  edits[row[:file]] << [loc.start_pos,loc.end_pos,replacement]
  ledger << {key:row[:key],sha:row[:sha],site:row[:site],original:,replacement:,contract:,steps:}
end
edits.each do |file,list|
  path = "#{dest}/#{file}"
  text = File.read(path)
  list.sort.reverse_each { |a,b,v| text[a...b] = v }
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.open("#{dest}/query_protocols.rbs","wx") do |f|
  interfaces.each { |signature,name| f.puts "interface #{name}[out T]\n  #{signature}\nend" }
end
File.write("#{out}/protocols.json",JSON.pretty_generate({verified:false,ledger:,interfaces:,concrete_increment:0,
  requires:["all inputs implement the selected literal operation returning T", "stable dispatch and transparent forwarding"],
  exclude:"T and the interface are parametric obligations; never count as concrete app slots or rename evidence"}))
p [ledger.length,interfaces.length]
