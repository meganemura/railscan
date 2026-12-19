require_relative "mint_replay"
require "open3"
root,ir,prior,out=ARGV
base=pin(prior,"56c733a173fd987ee5c53c5d0d53c777ed0296b3964e1c9132fc31b5b9a87a65").lines
rows=JSON.parse(pin(ir,"e382a40651f558fe8fdf92e2767000cc8b0f3effc592a1951d01f2c286d25142"))
sha="3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072"
pin("#{root}/app/models/oauth/error.rb",sha)
ids=(653..677).step(2).to_h{|i|[base.fetch(i-1).split("\t")[2].to_sym,i]}
calls=[]
sites={}
Dir.glob("#{root}/app/**/*.rb").sort.each do |p|
  src=File.binread(p)
  ast=Prism.parse(src)
  raise p unless ast.success?
  path=p.delete_prefix("#{root}/")
  todo=[ast.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    if Prism::CallNode===n && n.receiver&.slice=="Oauth::Error"
      id=ids.fetch(n.name)
      args=n.arguments&.arguments||[]
      raise n.slice if args.size>1 || n.block
      kind=case x=args.first
      when nil then :default
      when Prism::StringNode,Prism::InterpolatedStringNode then :text
      else
        raise n.slice unless x.slice=="invalid.record.errors.full_messages.to_sentence"
        :sentence
      end
      calls<<[id,kind,path,Digest::SHA256.hexdigest(src),n.location.start_line,n.slice]
    elsif path=="app/models/oauth/error.rb" && Prism::DefNode===n && ids.key?(n.name)
      i=ids.fetch(n.name)
      raise unless n.parameters.slice=="description = nil" && n.body.body.one?
      expr=n.body.body.first
      code,msg=expr.arguments.arguments
      raise unless expr.name==:new && !expr.receiver && expr.arguments.arguments.size==2 &&
        code.slice==":#{n.name}" && Prism::OrNode===msg && msg.left.slice=="description" &&
        Prism::StringNode===msg.right && !expr.block
      replay=MintReplay.new(sha)
      replay.match(n.body,rows.find{|r|r["line"]==i+1}.fetch("expr"))
      sites[i]=replay.keys
    end
  end
end
raise calls.size.inspect unless calls.size==46 && sites.keys.sort==ids.values.sort && calls.map(&:first).uniq.sort==sites.keys.sort
log,ok=Open3.capture2e("lean",File.join(__dir__,"Factory.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
p calls.map{|c|c[1]}.tally
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({sha:sha,sites:sites,calls:calls,requires:[
 "only enumerated factories create instances; no allocation bypass, reflective inputs or later field writes",
 "standard String interpolation, full_messages.to_sentence and Symbol conversions",
 "new binds both parameters, successful initialization precedes reads, stable dispatch",
 "frozen status table, default Symbol, Hash#compact removes only nil values"]}))
[:all,:no_sentence,:external_constructor,:mutable].each do |arm|
  slots=base.dup
  sigs=[]
  ids.each do |name,i|
    next if arm==:no_sentence && calls.any?{|j,k,*|j==i && k==:sentence}
    raise unless slots[i-1].end_with?("\tdescription\tuntyped\n") && slots[i].end_with?("\treturn\t::Oauth::Error\n")
    slots[i-1]=slots[i-1].sub(/untyped$/,"::String?")
    sigs<<[:singleton,name,"(?::String?) -> ::Oauth::Error"]
  end
  if sigs.size==13 && arm!=:external_constructor
    slots[649]=slots[649].sub(/untyped$/,"::Symbol")
    slots[650]=slots[650].sub(/untyped$/,"::String")
    if arm!=:mutable
      {647=>"::Symbol",648=>"::String",649=>"::Symbol"}.each do |i,ty|
        slots[i-1]=slots[i-1].sub(/untyped$/,ty)
        sigs<<[:instance,slots[i-1].split("\t")[2].to_sym,"() -> #{ty}"]
      end
      slots[645]=slots[645].sub("::Hash[untyped, untyped]","{ error: ::String, error_description: ::String }")
    end
  end
  path="#{out}/#{arm}"
  File.write("#{path}.tsv",slots.join)
  body=sigs.map{|s,m,t|"  def #{'self.' if s==:singleton}#{m}: #{t}\n"}.join
  File.write("#{path}.rbs","class ::Oauth::Error\n#{body}end\n")
  ds=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless ds.one? && ds.first.name.to_s=="::Oauth::Error" && ds.first.members.size==sigs.size
  ds.first.members.zip(sigs).each do |f,(s,m,t)|
    raise unless f.kind==s && f.name==m && f.overloads.one? &&
      f.overloads.first.method_type==RBS::Parser.parse_method_type(t)
  end
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [arm,strict,sigs.size,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
