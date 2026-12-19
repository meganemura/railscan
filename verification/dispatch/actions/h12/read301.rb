require "csv"
require "digest"
require "json"
require "rbs"
require "prism"
calls=JSON.parse(File.read(ARGV.fetch(0)))
pins=JSON.parse(File.read(ARGV.fetch(1))).fetch("pins")
trees={}
trace={}
[CSV,CSV::Parser,CSV::Writer].zip(%w[
3094b3c954b6c2d51a21301116b8b99d91f232129df4bc4eb0013cbc8b2c62b3
1e65ad676e94c31f933c23d342d758c3114bf477fd4b6ffcdf917c8fa1275ae9
00acca8d52662d166f74021624aa88ea5bdb6c8f37badce399bebc6f84f550a2
]).each do |k,sha|
  path=k.instance_method(:initialize).source_location.first
  raise unless Digest::SHA256.file(path).hexdigest==sha && pins[path]==sha
  trees[k]=Prism.parse_file(path).value
end
body=lambda do |klass,name|
  m=klass.instance_method(name)
  path,line=m.source_location
  raise unless m.owner==klass && path==klass.instance_method(:initialize).source_location.first
  trace["#{klass}##{name}"]=[path,line,pins.fetch(path)]
  trees[klass].breadth_first_search{|n|Prism::DefNode===n && n.name==name && n.location.start_line==line}.body.body
end
pclass=CSV::Parser
raise unless body.call(pclass,:initialize).last.slice=="prepare"
steps=body.call(pclass,:prepare).map(&:slice)
raise unless %w[prepare_variable prepare_line prepare_separators].all?{|s|steps.include?(s)}
guard=body.call(pclass,:prepare_variable).grep(Prism::IfNode).first
raise unless guard.statements.body.first.slice=="@liberal_parsing = true" && guard.subsequent.statements.body.first.slice=="@liberal_parsing = false"
raise unless body.call(pclass,:prepare_line).first.slice=="@lineno = 0"
raise unless body.call(pclass,:prepare_separators)[1].slice=="@column_separator = column_separator.to_s.encode(@encoding)"
raise unless body.call(CSV::Writer,:initialize)[2].slice=="@lineno = 0" && CSV::Writer.instance_method(:lineno).owner==CSV::Writer
specs={liberal_parsing?: [:liberal_parsing?,:liberal_parsing,"bool",[]],
  col_sep: [:column_separator,:column_separator,"::String",%w[ordinary_separator core_encode]],
  lineno: [:lineno,:lineno,"::Integer",%w[writer_closed core_integer_add]]}
rows=specs.map do |name,(reader,slot,type,extra)|
  target=body.call(pclass,reader)
  raise unless target.one? && target.first.slice=="@#{slot}"
  outer=body.call(CSV,name)
  raise unless outer.one?
  if name==:lineno
    raise unless outer.first.slice.gsub(/\s+/," ")=="if @writer @writer.lineno else parser.lineno end"
  else
    raise unless outer.first.slice=="parser.#{reader}"
  end
  site=calls.select{|c|c["caller"]==name.to_s && c["method"]=="parser"}.fetch(0)
  raise unless site["targets"].map{|t|t["host"]}.sort==%w[CSV CSV::TSV]
  deps=site["targets"].flat_map{|t|t["deps"]+t["requires"]}.uniq+extra+%w[normal_initialize no_early_escape closed_slot_writes stable_dispatch]
  sig="() -> #{type}"
  RBS::Parser.parse_method_type(sig)
  {name:,sig:,deps:,site:site["offset"],active:!deps.intersect?(ENV.fetch("HOLD","").split(","))}
end
[CSV,CSV::TSV].each do |k|
  [nil,false,true,{}].each do |opt|
    obj=k.new("a,b",liberal_parsing:opt,skip_blanks: :unexpected)
    raise unless obj.liberal_parsing? == !!opt && String===obj.col_sep && Integer===obj.lineno
    raise unless obj.skip_blanks? == :unexpected
    obj.shift
    raise unless obj.lineno==1
  end
  w=k.new(+"")
  w<<["x"]
  raise unless w.lineno==1
end
File.write(ARGV.fetch(2),JSON.pretty_generate({trace:,rows:}))
p rows.select{|r|r[:active]}.map{|r|r[:name]}
