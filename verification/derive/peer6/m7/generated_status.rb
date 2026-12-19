require_relative "forward_catalog"
app,base,out,lib=ARGV
pins={"enum"=>"d7752d205d3d58cecb99ec8f9126661a3cf9228791aa071a2bf5af5b7f5bc74c",
 "transactions"=>"554f7c061e14b7c38b95395a9d96bd210023355019bea1e91d88cc309354684e",
 "persistence"=>"160a406910c707f2bf9daf77882a4d1c5bf3b395249a4f8bc678611cfcf7fc05"}
pins.each{|name,sha|pin("#{lib}/#{name}.rb",sha)}
ledger=JSON.parse(pin("#{base}/ledger.json","121076aa5de7568568035b11950c53f23592be91ad1c901c854feb554ad42f73"))
rules={}
ledger.fetch("sites").each do |target,(macro,_,path,sha,line)|
  next unless macro=="enum"
  owner=target.split(".").first
  node=Prism.parse(pin("#{app}/#{path}",sha)).value.breadth_first_search do |n|
    Prism::CallNode===n && n.name==:enum && n.location.start_line==line
  end
  attr,values,opts=node.arguments.arguments
  if Prism::CallNode===values
    raise unless values.name==:index_by && values.block.slice=="&:itself"
    values=values.receiver
  end
  options=opts ? opts.elements.to_h{|p|[p.key.unescaped,p.value.slice]} : {}
  raise unless (options.keys-%w[prefix suffix default validate]).empty?
  names=values.elements.map do |v|
    raise unless Prism::StringNode===v || Prism::SymbolNode===v
    [options["prefix"]=="true" && attr.unescaped,v.unescaped,options["suffix"]=="true" && attr.unescaped].select{|a|a}.join("_")
  end
  names.each do |n|
    rules["#{owner}##{n}!"]=["true?",{forward:{inner:{wrap:{inner:{wrap:{inner:"bang"}}}}}},[target,owner+"#update!",owner+"#save!","transaction"]]
    rules["#{owner}##{n}?"]=["bool","predicate",[target,"ordinary equality"]]
  end
end
raise unless rules.size==36
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[decoded.json certificate.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
records={}
Dir["#{out}/sig/**/*.rbs"].sort.each do |file|
  raw=File.read(file)
  edits=[]
  RBS::Parser.parse_signature(raw).last.each do |c|
    next unless c.respond_to?(:members)
    origin=c.name.to_s
    owner=origin.delete_suffix("::_Record")
    c.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind==:instance
      key=owner+"#"+m.name.to_s
      returns=m.overloads.map{|o|o.method_type.type.return_type}
      before=returns.map(&:to_s)
      recipe=rules[key]
      if %i[save save! update update!].include?(m.name)
        bang=m.name.to_s.end_with?("!")
        ty=bang ? "true" : "bool"
        next unless before.uniq==[ty]
        expr={wrap:{inner:bang ? "bang" : "save"}}
        deps=["transaction",owner+(bang ? "#save!" : "#save")]
        if m.name.to_s.start_with?("update")
          expr={wrap:{inner:expr}}
          deps<<key
        end
        recipe=[ty+"?",expr,deps]
      elsif recipe
        raise key unless before==["untyped"] && slots(m)=={"return"=>false}
      else
        next
      end
      raise key if records.key?(key)
      ty,rule,deps=recipe
      records[key]={origin:origin,owner:owner,name:m.name,rule:rule,before:before,deps:deps,ty:ty}
      returns.each do |t|
        loc=t.location
        raise unless raw[loc.start_pos...loc.end_pos]==t.to_s
        edits<<[loc.start_pos,loc.end_pos,ty]
      end
    end
  end
  next if edits.empty?
  edits.sort.reverse_each{|a,b,ty|raw[a...b]=ty}
  File.write(file,raw)
end
raise unless (rules.keys-records.keys).empty?
p records.values.group_by{|r|r[:ty]}.transform_values{|g|[g.size,g.sum{|r|r[:before].size}]}
def resolve(root,records)
  loader=RBS::EnvironmentLoader.new
  loader.add(path:Pathname("#{root}/sig"))
  env=RBS::Environment.from_loader(loader).resolve_type_names
  b=RBS::DefinitionBuilder.new(env:env)
  names=(env.class_decls.keys+env.interface_decls.keys).to_h{|k|[k.to_s,k]}
  records.map do |key,r|
    owner=names.fetch(r[:owner])
    definition=env.interface_decls.key?(owner) ? b.build_interface(owner) : b.build_instance(owner)
    m=definition.methods.fetch(r[:name])
    raise key unless bound(m,r[:origin])
    [key,m.method_types.map{|mt|[mt.to_s,mt.type.return_type.to_s]}]
  end.to_h
end
prev=resolve(base,records)
post=resolve(out,records)
good=records.map do |key,r|
  old=prev.fetch(key)
  fresh=post.fetch(key)
  raise key unless old.map(&:last)==r[:before] && old.size==fresh.size
  old.zip(fresh).each do |(x,t),(y,u)|
    raise key unless x.end_with?(" -> "+t) && y==x.delete_suffix(t)+u && u==r[:ty]
  end
  {rule:r[:rule],deps:r[:deps],active:r[:deps],returns:fresh.map(&:last)}
end
bad=good.flat_map do |c|
  c[:deps].map{|d|c.merge(active:c[:deps]-[d])}+
    c[:returns].each_index.map{|i|c.merge(returns:c[:returns].dup.tap{|a|a[i]="true"})}
end
drop=records.keys.zip(good).filter_map{|k,c|k if c[:deps].include?("::Book#update!")}
raise unless drop.size==8
file="#{out}/status.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"GeneratedStatus.lean"),file)
raise log[0,330] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
p [records.size,bad.size,drop]
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},records:records,rails:pins,
  requires:["standard persistence and transaction wrappers, ordinary enum dispatch and equality",
    "all model mappings active, no nonlocal return, no inference of commit from status",
    "bag of returns only, no general argument acceptance or rename guarantee"]}))
