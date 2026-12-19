require "json"
require "rbs"
base,out=ARGV
base=File.readlines(base,chomp:true).map{|x|x.split("\t")}
slots=File.readlines("#{out}/calls/envelopes.tsv",chomp:true).map{|x|x.split("\t")}
raise unless slots.size==944 && slots.map{|r|r.take(4)}==base.map{|r|r.take(4)}
groups=JSON.parse(File.read("#{out}/pair/pair-ledger.json")).map do |r|
  ids=slots.each_index.select{|i|slots[i].first(3)==["::Oauth::Scoped::ClassMethods","false",r["name"]]}.map(&:succ)
  [r["name"],ids,[]]
end
JSON.parse(File.read("#{out}/calls/calls-ledger.json")).each do |r|
  groups<<[slots.fetch(r["line"]-1)[2],[r["line"]],r["requires"]]
end
raise unless groups.flat_map{|_,ids,_|ids}.sort==slots.each_index.select{|i|slots[i]!=base[i]}.map(&:succ)
decls=%w[pair calls].flat_map{|k|RBS::Parser.parse_signature(File.read("#{out}/#{k}/#{k}.rbs")).last}
raise unless decls.flat_map{|d|d.members.map{|m|m.name.to_s}}==groups.map(&:first)
[[],[737],[731],[737,731]].zip([373,370,368,365]).each do |cut,expected|
  held=cut.dup
  loop do
    previous=held.dup
    groups.each{|_,ids,deps|held|=ids unless ((ids+deps)&held).empty?}
    break if held==previous
  end
  kept=groups.filter_map{|name,ids,_|name if (ids&held).empty?}
  table=slots.each_with_index.map{|row,i|held.include?(i+1) ? base.fetch(i) : row}
  data=table.drop(1)
  count=data.count{|r|r.last!="untyped"}
  raise unless count==expected
  puts [cut,count,data.group_by{|r|r.take(3)}.values.map{|rs|rs.map{|r|r.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :complete}}.tally].inspect
  file=decls.filter_map do |d|
    ms=d.members.select{|m|kept.include?(m.name.to_s)}
    next if ms.empty?
    [d.location.source.lines.first.chomp,*ms.map{|m|"  "+m.location.source},"end"].join("\n")
  end.join("\n")
  check=RBS::Parser.parse_signature(file).last.flat_map{|d|d.members}
  raise unless check.map(&:name).map(&:to_s)==kept && check.all?{|m|m.overloads.size==(groups.assoc(m.name.to_s)[1].size>1 ? 2 : 1)}
  File.write("#{out}/cut-#{cut.join('-')}.rbs",file)
end
