require_relative "mint_replay"
require "open3"
base,root,out=ARGV
stages=%w[cable2 cb1 search1 hl1 qi1/arm0 pos2 tok2 ae1 render1 prov1 move1 retry2 ty1 lock1 dj1 reg1 col1]
stages.concat(ARGV.drop(3))
rows=JSON.parse(pin("#{base}/decoded.json","0d5ccf656da47d532d0960246366d818f799005264470e186ba68a0797f41434"))
def indexed(rows)
  idx=rows.to_h{|r|[r.fetch("key"),r]}
  raise unless rows.size==943 && idx.size==943
  idx
end
old=indexed(rows)
events=[]
stages.each do |stage|
  now=indexed(JSON.parse(File.read("#{root}/#{stage}/decoded.json")))
  raise unless old.keys.sort==now.keys.sort
  raw=File.read("#{root}/#{stage.delete_suffix('/arm0')}/ledger.json")
  doc=JSON.parse(raw)
  changes=now.values.select{|r|old.fetch(r["key"])["type"]!=r["type"]}
  rules=case stage
  when "cable2" then doc.fetch("rules").transform_values{["::User?"]}
  when "cb1" then changes.to_h{|r|[r["line"].to_s,[doc.fetch("values").fetch(r["key"].last(2).join("."))]]}
  when "qi1/arm0" then {"403"=>["::String?"]}
  when "retry2" then doc.fetch("app").merge(doc.fetch("shared"),doc.fetch("test"))
  else doc.fetch("rules")
  end
  raise stage unless rules.keys.map(&:to_i).sort==changes.map{|r|r["line"]}.sort
  changes.each do |r|
    prev=old.fetch(r["key"])
    raise stage unless prev["line"]==r["line"] && rules.fetch(r["line"].to_s).first==r["type"]
    events<<[stage,r["key"],prev["type"],r["type"],Digest::SHA256.hexdigest(raw)]
  end
  old=now
end
def slot(f,name)
  return f.return_type if name=="return"
  return f.rest_positionals.type if name=="*"
  return f.rest_keywords.type if name=="**"
  ps=[*f.required_positionals,*f.optional_positionals,*f.trailing_positionals,f.rest_positionals,f.rest_keywords].compact
  hits=ps.select{|p|p.name.to_s==name}
  hits<<f.required_keywords[name.to_sym]<<f.optional_keywords[name.to_sym]
  raise name unless hits.compact.one?
  hits.compact.first.type
end
def atom(t)
  case t
  when RBS::Types::Optional then atom(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|x|atom(x)}
  when RBS::Types::Bases::Bottom then []
  else [t.to_s]
  end
end
def canon(ts)
  return "bot" if ts.one? && ts.first.is_a?(RBS::Types::Bases::Bottom)
  values=ts.flat_map{|x|atom(x)}.uniq.sort
  raise if values.empty?
  values.join(" | ")
end
cache={}
expected=[]
actual=[]
old.sort.each do |key,row|
  owner,side,name,arg=key
  path=row.fetch("path")
  decls=cache[path] ||= RBS::Parser.parse_signature(File.read("#{root}/#{stages.last}/sig/#{path}")).last
  ms=decls.select{|c|[owner,owner+"::_Record"].include?(c.name.to_s)}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
  matches=ms.select{|m|m.name.to_s==name && m.kind==(side=="true" ? :singleton : :instance)}
  raise key.inspect unless matches.one?
  methods=matches.first.overloads.map(&:method_type)
  types=methods.map{|m|slot(m.type,arg)}
  if ["R","R?"].include?(row["type"])
    raise unless methods.one? && methods.first.type_params.map(&:name)==[:R] &&
      methods.first.block&.required && methods.first.block.type.return_type.is_a?(RBS::Types::Variable) &&
      methods.first.block.type.return_type.name==:R
    rt=types.first
    rt=rt.type if rt.is_a?(RBS::Types::Optional)
    raise unless rt.is_a?(RBS::Types::Variable) && rt.name==:R
  end
  if row["type"].match?(/\bInput\b/)
    raise unless methods.one? && methods.first.type_params.map{|p|[p.name,p.upper_bound.to_s]}==[[:Input,"::_ToStr"]]
    input=methods.first.type.required_positionals.fetch(0).type
    result=methods.first.type.return_type
    raise unless input.is_a?(RBS::Types::Variable) && input.name==:Input && result.is_a?(RBS::Types::Union) &&
      result.types.any?{|t|t.is_a?(RBS::Types::Variable) && t.name==:Input}
  end
  if row["type"]=="Value"
    m=methods.first
    raise unless methods.one? && m.type_params.map{|p|[p.name,p.upper_bound]}==[[:Value,nil]]
    args=m.type.required_positionals
    raise unless args.one? && args.first.name==:content && [args.first.type,m.type.return_type].all?{|t|t.is_a?(RBS::Types::Variable) && t.name==:Value}
  end
  read=canon(types)
  want=canon([RBS::Parser.parse_type(row["type"],variables:[:R,:Input,:Value])])
  if want=="untyped" && (read=="void" && name=="initialize" || key==["::Leaf","false","fingerprint","return"] && read=="::String")
    raise unless row["before"]==read
    read="untyped"
  end
  p [key,want,read] unless want==read
  expected<<{key:JSON.generate(key),value:want}
  actual<<{key:JSON.generate(key),value:read}
end
p [events.size,events.map{|x|x[1]}.uniq.size]
Dir.mkdir(out)
File.write("#{out}/events.json",JSON.generate(events))
file="#{out}/slots.json"
File.write(file,JSON.generate([expected,actual]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"SlotAudit.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[ARGV.size==3 ? 735 : expected.count{|x|!%w[untyped void bot].include?(x[:value])},[true,false,false,false,false,false]]
