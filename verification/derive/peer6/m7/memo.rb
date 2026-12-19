require_relative "mint_replay"
require "open3"
root,table,out=ARGV
base=pin(table,"bebef1aa4b899a17f35273df8a6602abfeb5262c1cef353fe5389f2db56005bb").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
def inspect_writes(ast)
  writes=[]
  stack=[ast]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless n.type.to_s.match?(/instance_variable_.*(write|target)_node/)
    writes<<n.slice if [:@authenticated_by,:@leafable_name].include?(n.name)
  end
  writes
end
writes=[]
children=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  ast=Prism.parse(File.binread(path))
  raise path unless ast.success?
  writes.concat(inspect_writes(ast.value))
  nodes=[ast.value]
  until nodes.empty?
    n=nodes.pop
    nodes.concat(n.compact_child_nodes)
    children<<n.constant_path.slice if Prism::ClassNode===n && n.superclass&.slice=="LeafablesController"
  end
end
raise unless children.sort==%w[PagesController PicturesController SectionsController]
raise writes.inspect unless writes.sort==['@authenticated_by = method.to_s.inquiry','@authenticated_by ||= "".inquiry','@leafable_name ||= ActiveModel::Name.new(self).singular.inquiry'].sort
raise unless inspect_writes(Prism.parse("@leafable_name, x = 1, 2").value).size==1
log,ok=Open3.capture2e("lean",File.join(__dir__,"Memo.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
inq="::ActiveSupport::StringInquirer"
raise unless [113,134].all?{|i|base[i-1].end_with?("\t#{inq}\n")}
rules={97=>[inq,[113,134,:helper]],413=>[inq,[:class_cache]],406=>[inq,[413,:class_dispatch]],
  883=>["::String",[:inflection]],885=>["::String",[883]],886=>["(singleton(::Page) | singleton(::Picture) | singleton(::Section))",[883,:controllers]]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,writes:writes,children:children,rules:rules,
 requires:["nil initialization, all exceptional writes covered","no reflective or external field modification",
 "standard Name.singular, to_s, inquiry, remove, underscore, demodulize and singularize",
 "helper forwards to same controller method on normal calls","only three concrete controllers, conventional constants, stable dispatch"]}))
[nil,:helper,:class_cache,:controllers,:inflection].each do |cut|
  slots=base.dup
  kept={}
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.any?{|d|rules.key?(d) && !kept.key?(d)}
    o,s,m,k,t=slots[i-1].chomp.split("\t")
    raise unless [s,k,t]==["false","return","untyped"]
    slots[i-1]=slots[i-1].sub(/untyped$/,ty)
    kept[i]=[o,m,ty]
  end
  path="#{out}/#{cut||'all'}"
  File.write("#{path}.tsv",slots.join)
  sigs=kept.reject{|i,_|i==97}.values.group_by(&:first)
  text=sigs.map do |o,ms|
    body=ms.map{|_,m,t|"  #{'private ' if o=='::SetBookLeaf'}def #{m}: () -> #{t}\n"}.join
    "module #{o}\n#{body}end\n"
  end.join
  File.write("#{path}.rbs",text)
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless ds.size==sigs.size
  ds.each do |decl|
    ms=sigs.fetch(decl.name.to_s)
    raise unless ms.size==decl.members.size
    decl.members.zip(ms).each do |f,(o,m,t)|
      raise unless f.name.to_s==m && f.kind==:instance && f.visibility==(o=="::SetBookLeaf" ? :private : nil) &&
        f.overloads.one? && f.overloads.first.method_type==RBS::Parser.parse_method_type("() -> #{t}")
    end
  end
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [cut,strict,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
__END__
f0da5cb6ef35709d5d8bc3c34a54b148a46772ffdd5e5b428b50c453d8cafd5f  app/controllers/application_controller.rb
49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755  app/controllers/concerns/authentication.rb
2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6  app/controllers/concerns/set_book_leaf.rb
613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6  app/controllers/leafables_controller.rb
e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2  app/controllers/pages_controller.rb
2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35  app/controllers/pictures_controller.rb
cb341299b15695b455670998da1228c02a0044eb6e345b4edf2c97e786e74dd8  app/controllers/sections_controller.rb
68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903  app/models/leafable.rb
4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde  app/models/page.rb
ea906ca71641deb99982b83cfc0b800813a7e888f6de1cab8405e803d676d819  app/models/picture.rb
bae189e41c6f19ab4922b96292dc9849584c14a570c6ecb72026d11ff07d19f9  app/models/section.rb
