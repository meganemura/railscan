require_relative "forward_catalog"
base,out = ARGV
def read(src)
  RBS::Parser.parse_signature(src).last.flat_map do |decl|
    next [] unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).map do |m|
      [[decl.name.to_s,m.name.to_s], [m.kind,m.visibility,branches(m)]]
    end
  end
end
orig = read(pin("#{base}/candidate.rbs","07e90b07cc7f7e7c56dd583563c3b6ed8427e98abab2f224253a8dc6b8ebd9a3"))
rows = JSON.load_file("#{out}/loops.json")
raise unless rows.map { |r| r.values_at(0,4,5) } == [[18,173,"each"],[948,900,"reverse_each"],[951,1022,"gsub"]]
ref = rows.to_h do |_,owner,name,t,*|
  matches = orig.select { |key,_| key == [owner,name] }
  raise unless matches.one?
  key,m = matches.first
  raise unless m.last.one? && RBS::Parser.parse_method_type(m.last.first).type.return_type.to_s == RBS::Parser.parse_type(t).to_s
  [key,m]
end
clean,nullable,unknown = %w[clean nullable unknown].map do |stem|
  pairs = read(File.read("#{out}/#{stem}.rbs"))
  raise unless pairs.to_h.size == pairs.size
  pairs.to_h
end
raise [ref,clean].inspect unless clean == ref
target = rows.fetch(1).values_at(1,2)
raise unless unknown == ref.except(target)
raise unless nullable.except(target) == unknown && nullable.size == ref.size
key = nullable.fetch(target).last.first
raise key unless key == ref.fetch(target).last.first.sub("[ ::String,","[ ::String?,")
p [clean.size,nullable.size,unknown.size,key]

# Apply only these two edits to the frozen inventory. Preserve every denominator row.
source = File.read("#{base}/candidate.rbs")
ledger = JSON.load_file("#{base}/actual.json")
raise unless ledger.size == 1143 && JSON.parse(ledger[977][0]).first == ["::StoryImage","instance","path"]
withdrawn = ["::StoryImage","path"]
edits = {}
RBS::Parser.parse_signature(source).last.each do |decl|
  next unless decl.respond_to?(:members)
  decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    k = [decl.name.to_s,m.name.to_s]
    next unless [withdrawn,target].include?(k)
    raise if edits.key?(k) || m.kind != :instance || m.location.start_line != m.location.end_line
    edits[k] = m.location.start_line-1
  end
end
%w[clean nullable unknown].each do |stem|
  lines = source.lines
  lines[edits.fetch(withdrawn)] = ""
  expected = orig.reject { |k,_| k == withdrawn }
  updated = ledger.map(&:dup)
  updated[977][1] = nil
  if stem == "nullable"
    lines[edits.fetch(target)] = "  def #{target.last}: #{key}\n"
    expected = expected.map { |k,v| [k,k == target ? nullable.fetch(k) : v] }
    updated[948][1] = RBS::Parser.parse_method_type(key).type.return_type.to_s
  elsif stem == "unknown"
    lines[edits.fetch(target)] = ""
    expected = expected.reject { |k,_| k == target }
    (946..948).each { |i| updated[i][1] = nil }
  end
  path = "#{out}/full_#{stem}"
  File.write(path+".rbs",lines.join)
  raise unless read(File.read(path+".rbs")) == expected
  File.write(path+".json",JSON.generate(updated))
  groups = updated.group_by { |k,_| JSON.parse(k).take(4) }.values
  raise unless groups.size == 769
  p [stem,updated.count(&:last),groups.map { |g| g.all?(&:last) ? :full : g.any?(&:last) ? :partial : :missing }.tally]
end
