require_relative "concern_read"
dir = ARGV.fetch(0)
read = ->(n) { JSON.load_file("#{dir}/#{n}.json") }
paths = read.call("scope_paths")
observed = read.call("scope_results").fetch("results")
gates = read.call("scope_gate")
facts = read.call("many_graph")
raise unless paths.size == 26 && gates.size == paths.size && observed.size == 182
drop = []
paths.zip(gates,facts).each do |r,ok,f|
  key = r.values_at("owner","name")
  raise unless key == f.values_at("owner","name")
  results = observed.select { |row| row.take(2) == key }
  raise unless results.map { |v| v[2] }.sort == %w[cold emptyIds emptyWrite idWrite read warm write]
  results.each do |_,_,op,status,detail|
    if !ok && %w[idWrite write].include?(op)
      error = r["nested"] ? "HasManyThroughNestedAssociationsAreReadonly" : "HasManyThroughCantAssociateThroughHasOneOrManyReflection"
      raise unless status == "raise" && detail == "ActiveRecord::#{error}"
    else
      raise unless status == "normal"
    end
  end
  unless ok
    f.fetch("names").values_at(1,3).each { |n| drop << ["::#{key.first}",n] }
  end
end
raw = File.read("#{dir}/graph.rbs")
raise unless Digest::SHA256.hexdigest(raw) == "d3f8a9ea6d6b7d8112f23bc8bceda83a80aa565e85a495b8347207d3b0718429"
lines = raw.lines
RBS::Parser.parse_signature(raw).last.each do |c|
  c.members.each do |m|
    next unless drop.include?([c.name.to_s,m.name.to_s])
    raise unless m.location.start_line == m.location.end_line
    lines[m.location.start_line-1] = ""
  end
end
out = "#{dir}/scope_filtered.rbs"
File.write(out,lines.join)
rows = decode(File.read(out))
raise unless rows.size == 1038 && rows == decode(raw).reject { |m| drop.include?(m.take(2)) }
p drop
