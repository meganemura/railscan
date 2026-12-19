require_relative "mint_replay"
require "open3"
root,ir,table,witness,out=ARGV
base=pin(table,"37a436cd64d45d9246090eecae9831bca9f186ad2e6522f30cf563bdbd7516b7").lines
rows=JSON.parse(pin(ir,"e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
Dir.mkdir(out)
# Reuse only the independent Ripper half. The other side is the saved IR.
src=pin(witness,"cb7c7dd5b930592ddbe444a842bff17fad89854d503a09b4b0461cb4671957ca")
File.write("#{out}/syntax.rb",src.sub('require_relative "lower"',''))
require File.expand_path("#{out}/syntax.rb")
class TextReplay < MintReplay
  def match(n,e)
    return super unless Prism::IntegerNode===n
    raise unless e=={"node"=>{"op"=>"int","arg"=>n.value.to_s,"xs"=>[]}}
  end
end
matched={}
evidence={}
{"leafable"=>[408,409,411,412],"page"=>[772,773,776,780,782,783,787],"section"=>[857,858]}.each do |name,ids|
  path="app/models/#{name}.rb"
  ast=Prism.parse_file("#{root}/#{path}")
  raise unless ast.success?
  ids.each do |i|
    o,s,m=base[i-1].split("\t")
    ds=definitions(ast.value).select{|a,n|a==o && n.name.to_s==m}
    raise m unless ds.one? && s=="false"
    n=ds.first.last
    expr=rows.find{|r|r["line"]==i}.fetch("expr")
    a=TextReplay.new(pins[path])
    a.match(n.body,expr)
    evidence[i]=a.keys
    begin
      matched[i]={src:Witness.new(n.slice,pins[path],n.location.start_offset).body(m),ir:expr}
    rescue Witness::Unsupported
      next
    end
  end
end
p matched.keys
def replay(out,key,rows)
  path="#{out}/#{key}.json"
  File.write(path,JSON.pretty_generate(rows))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"SourceRule.lean"),path)
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last)
end
raise unless matched.keys==[408,409,412,772,787,857] && replay(out,:match,matched.values)==[true]*6
bad=JSON.parse(JSON.generate(matched.values))
bad[0]["src"]={"truth"=>{"value"=>true}}
bad[4].fetch("src").fetch("message")["safe"]=true
raise unless replay(out,:reject,[bad[0],bad[4]])==[false,false]
text="::String"
rules={
  787=>["::Integer",[775,:split]],772=>[text,[774]],857=>["::String?",[:schema]],
  781=>[text,[775,:first]],780=>[text,[781,:renderer]],773=>[text,[780,:first]],
  776=>[text,[780,:content]],782=>[text,[776,:escape]],410=>[text,[773,:to_s]],
  411=>[text,[410,:content]],783=>[text,[411,773]],858=>[text,[411,:to_s]],
  408=>["::String?",[782,857,:family]],409=>["::String?",[783,858,:family]],
  412=>["::Integer?",[787,:family]],362=>["::String?",[408,:delegate]]
}
raise unless [774,775].all?{|i|base[i-1].end_with?("\t::String\n")}
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,sites:evidence,witness:matched.keys,rules:rules,
 requires:["all concrete dispatch targets Page Section Picture, no other overrides or renderer replacement",
 "stable page projection, Section.body String or nil, no other inputs for private methods",
 "normal renderer and ActionText plain conversion return text, HTML escaping returns String subtype",
 "String.first(1024) text, split.size integer, delegation forwards unchanged",
 "Ripper slice, IR decoding, nominal mapping, public API contracts"]}))
[nil,:family,:split,:renderer,:schema].each do |cut|
  slots=base.dup
  kept={}
  rules.each do |i,(t,deps)|
    next if deps.include?(cut) || deps.any?{|j|rules.key?(j) && !kept[j]}
    raise unless slots[i-1].end_with?("\tuntyped\n")
    slots[i-1]=slots[i-1].sub(/untyped$/,t)
    kept[i]=t
  end
  raise if cut==:split && kept[412]
  raise if cut==:family && [408,409,412,362].any?{|i|kept[i]}
  path="#{out}/#{cut||'all'}"
  File.write("#{path}.tsv",slots.join)
  sigs=kept.filter_map do |i,ty|
    o,s,m,k,t=slots.fetch(i-1).chomp.split("\t")
    next if i==362 || k!="return"
    arg={411=>410,780=>781}[i]
    [o,m,[411,776,780].include?(i) ? :private : nil,"(#{kept.fetch(arg) if arg}) -> #{ty}"]
  end
  rbs=sigs.group_by(&:first).map do |o,ms|
    body=ms.map{|_,m,v,t|"  #{'private ' if v}def #{m}: #{t}\n"}.join
    "#{o=='::Leafable' ? 'module' : 'class'} #{o}\n#{body}end\n"
  end.join
  File.write("#{path}.rbs",rbs)
  read=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last.flat_map do |d|
    d.members.map do |m|
      raise unless m.kind==:instance && m.overloads.one?
      [d.name.to_s,m.name.to_s,m.visibility,m.overloads.first.method_type]
    end
  end
  raise unless read.sort_by{|r|r.take(2)}==sigs.map{|*a,t|a+[RBS::Parser.parse_method_type(t)]}.sort_by{|r|r.take(2)}
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [cut,strict,sigs.size,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
__END__
68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903  app/models/leafable.rb
6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca  app/models/leaf.rb
4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde  app/models/page.rb
bae189e41c6f19ab4922b96292dc9849584c14a570c6ecb72026d11ff07d19f9  app/models/section.rb
ea906ca71641deb99982b83cfc0b800813a7e888f6de1cab8405e803d676d819  app/models/picture.rb
2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408  db/schema.rb
