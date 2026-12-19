# Export research slots without assuming that static owners were booted.
require_relative "inventory"
root,dir,out=ARGV
source=Inventory.sources(root)
ledger=File.read("#{dir}/whole.json")
rbs=File.read("#{dir}/candidate.rbs")
raise unless Digest::SHA256.hexdigest(ledger)=="40b5825f3b0b329c843b3375c44f588072292ab977ec0cff35d2ed2c26094148"
raise unless Digest::SHA256.hexdigest(rbs)=="594d89772fb58c253a8c3746e835f85bb4dd98937b8a316f21c21f1d945402d4"
groups=JSON.parse(ledger)
raise unless groups.size==source.size && groups.size==523
signatures={}
RBS::Parser.parse_signature(rbs).last.each do |d|
  d.members.each do |m|
    key=[d.name.to_s,m.kind.to_s,m.name.to_s]
    raise if signatures.key?(key) || !m.overloads.one?
    signatures[key]=m.overloads.first.method_type
  end
end
entries=[]
groups.zip(source).each do |g,r|
  slots=g.fetch("slots")
  slots.each_with_index do |s,i|
    raise unless s["id"]==JSON.generate([r[:key],r[:path],r[:sha],r[:site],i])
  end
  next unless g["declared"]
  key=JSON.parse(g.fetch("key"))
  sig=signatures.delete(key) or raise
  next if g["initializer"] && sig.to_s=="() -> void"
  fn=sig.type
  raise if fn.rest_positionals || fn.rest_keywords || !fn.trailing_positionals.empty? || sig.block
  pos=fn.required_positionals.dup
  opt=fn.optional_positionals.dup
  kw=fn.required_keywords.dup
  defaults=fn.optional_keywords.dup
  pairs=Array(r[:node].parameters&.compact_child_nodes).map do |param|
    value=case param.type
    when :required_parameter_node then pos.shift
    when :optional_parameter_node then opt.shift
    when :required_keyword_parameter_node then kw.delete(param.name)
    when :optional_keyword_parameter_node then defaults.delete(param.name)
    end
    [param.name.to_s,value.type.to_s]
  end
  raise unless [pos,opt,kw,defaults].all?(&:empty?)
  pairs << ["return",fn.return_type.to_s]
  raise unless pairs.size==slots.size
  pairs.zip(slots).each do |(slot,ty),s|
    raise unless ty==s["derived"] && ty==s["decoded"] && !ty.include?("untyped")
    entries << [key.first,(key[1]=="singleton").to_s,key.last,slot,ty,g["rule"],s["id"]]
  end
end
raise unless signatures.empty? && entries.size==292
raise unless entries.map{_1.first(4)}.uniq.size==entries.size
File.open(out,"w") do |f|
  f.puts "owner\tsingleton\tname\tslot\ttype\trule\tid"
  entries.sort.each{|row|f.puts row.join("\t")}
end
