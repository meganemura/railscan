require_relative "forward_catalog"
base,s,out=ARGV
refs=JSON.parse(pin("#{s}/joint/refs.json","dad6e48453592d0164fe373667157d0bfe4b51194d11753698d56bfad22f46a0"))
original=pin("#{base}/sig/_views.rbs","7cb5e129101e77f074758829493085775631c2484875b4075c360e3b8cada379").lines
full=pin("#{s}/cache/sig/_views.rbs","0350f3dd9a33c4c7c2ffdc14dcada1d7ddcd7d56a78934ffa0db2e25abe6c347").lines
def parse_rows(lines)
  rows={}
  RBS::Parser.parse_signature(lines.join).last.grep(RBS::AST::Declarations::Class).each do |d|
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      k=[d.name.to_s,m.name.to_s]
      raise if rows.key?(k)
      rows[k]=[m.location.start_line-1,branches(m)]
    end
  end
  rows
end
old=parse_rows(original)
new_rows=parse_rows(full)
raise unless old.keys==new_rows.keys && old.keys==refs.map{|r|r.values_at("view","name")}
groups=%w[app api flash cache].map{|k|JSON.load_file("#{s}/#{k}/refs.json").map{|r|r["name"]}.uniq}
raise unless groups.flatten.uniq.size==19 && groups.flatten.size==19
trials=(0...16).map{|mask|[groups.each_index.select{|i|mask[i]==1}.flat_map{|i|groups[i]},[]]}
trials+=refs.flat_map{|r|r["hosts"]}.uniq.map{|h|[[],[h]]}
Dir.mkdir(out)
evidence=trials.each_with_index.map do |(names,hosts),i|
  lines=full.dup
  refs.each do |r|
    next if !names.include?(r["name"]) && (r["hosts"] & hosts).empty?
    idx=old.fetch(r.values_at("view","name")).first
    lines[idx]=original[idx]
  end
  raise if i==15 && lines!=original
  file="#{out}/#{i}.rbs"
  File.write(file,lines.join)
  got=parse_rows(File.readlines(file))
  raise unless got.keys==old.keys
  active=got.map do |key,v|
    raise unless v==old.fetch(key) || v==new_rows.fetch(key)
    v!=old.fetch(key)
  end
  {dropNames:names,dropHosts:hosts,active:}
end
File.write("#{out}/cases.json",JSON.generate(evidence))
p evidence.take(16).map{|t|t[:active].count(true)}
p evidence.drop(16).map{|t|t[:active].count(false)}.tally
