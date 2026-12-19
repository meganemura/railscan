require "digest"
require "json"
require "rbs"

base,research,out=ARGV
def load_rows(file,sha,header)
  raw=File.binread(file)
  raise file unless Digest::SHA256.hexdigest(raw)==sha
  lines=raw.lines(chomp:true)
  raise file unless lines.shift.split("\t")==header
  rows={}
  lines.each do |l|
    fields=l.split("\t",-1)
    key=fields.first(4)
    raise l unless fields.size==header.size && !rows.key?(key)
    rows[key]=fields.drop(4)
  end
  rows
end
keys=%w[owner singleton name slot type]
b=load_rows(base,"9ea193f98508bc21613b3682b50170ed74f822df90184ed89b7bac309efdb0d4",keys)
r=load_rows(research,"8e5eac384e24a162acfbf410ddefce5a455d84524372341d07bf68f72c4b30ca",keys+%w[rule id])
raise unless b.size==943 && r.size==292 && (r.keys-b.keys).empty?
methods=b.keys.group_by{|k|k.take(3)}
raise unless methods.size==613 && methods.values.all?{|g|g.count{|k|k.last=="return"}==1}
r.keys.group_by{|k|k.take(3)}.each{|m,g|raise unless methods.fetch(m).sort==g.sort}
def label(before,proposal)
  return "absent" unless proposal
  return "fill" if before=="untyped"
  return "same" if before==proposal
  node=RBS::Parser.parse_type(proposal)
  if RBS::Types::Optional===node && before=="#{node.type} | nil"
    return "optional"
  end
  "review"
end
rows=b.map do |key,(before)|
  proposal,rule,id=r[key]
  status=label(before,proposal)
  after=status=="fill" ? proposal : before
  raise if status=="fill" && (after.include?("untyped") || after=="void")
  {key:JSON.generate(key),before:before,proposal:proposal,after:after,status:status,rule:rule,id:id}
end
def report(rows,stage)
  groups=rows.group_by{|x|JSON.parse(x[:key]).first(3)}
  typed=rows.select{|x|x[stage]!="untyped"}
  p [stage,typed.size,typed.count{|x|JSON.parse(x[:key]).last=="return"},
    groups.values.map{|g|n=g.count{|x|x[stage]!="untyped"};n==0 ? :none : n==g.size ? :full : :partial}.tally]
end
p rows.map{_1[:status]}.tally
report(rows,:before)
report(rows,:after)
File.write(out,JSON.generate(rows))
