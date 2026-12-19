require "prism"
require "digest"
require "json"
require "fileutils"
require "rbs"

def nodes(tree,kind)
  list=[]
  tree.breadth_first_search { |n| list << n if kind === n; false }
  list
end

def ast(file,root,facts)
  sha=facts.dig("inputs","files",file)
  src=File.binread("#{root}/#{file}")
  raise file unless Digest::SHA256.hexdigest(src)==sha
  parsed=Prism.parse(src)
  raise file unless parsed.success?
  parsed.value
end

# Recover a same-frame relation seed for each argument, including a collection
# delegate. Bail out on a competing origin rather than trusting the last visit.
def relation_origin(site,root,facts,decls)
  node,file,method=site
  body=method.body
  body=body.statements if Prism::BeginNode === body
  return unless Prism::StatementsNode === body
  arg=node.arguments.arguments.first
  return unless Prism::InstanceVariableReadNode === arg
  writes=body.body.grep(Prism::InstanceVariableWriteNode).select { _1.location.end_offset<node.location.start_offset }
  targets=writes.select { _1.name==arg.name }
  return unless targets.one?
  limit=targets.first.value
  return unless Prism::CallNode === limit && limit.name==:limit && !limit.block
  select=limit.receiver
  return unless Prism::CallNode === select && select.name==:select && !select.block && select.arguments
  access=select.receiver
  return unless Prism::CallNode === access && !access.block && !access.arguments && Prism::InstanceVariableReadNode === access.receiver
  seeds=writes.select { _1.name==access.receiver.name }
  return unless seeds.one? && seeds.first.location.end_offset < targets.first.location.start_offset
  find=seeds.first.value
  return unless Prism::CallNode === find && !find.receiver
  types=decls[[file,find.location.start_line,find.location.start_column,find.name.to_s]]
  return unless types && types["method_decls"].one?
  parent=facts["models"].find { "::"+_1["name"]==types["return_type"] }
  return unless parent
  name=access.name.to_s
  assoc=parent["associations"].find { _1["name"]==name }
  via=nil
  unless assoc
    return if ENV["NO_DELEGATE"]
    model=ast(parent["path"],root,facts)
    ds=nodes(model,Prism::CallNode).select { |x| x.name==:delegate && !x.receiver && x.arguments&.arguments&.first&.slice==":"+name }
    return unless ds.one?
    opts=ds.first.arguments.arguments.last
    return unless Prism::KeywordHashNode === opts && opts.elements.one? && opts.elements.first.key.slice=="to:"
    assoc=parent["associations"].find { ":"+_1["name"]==opts.elements.first.value.slice }
    return unless assoc
    target=facts["models"].find { _1["name"]==assoc["model"] }
    return unless target && target.dig("class_method_owners",name,"owner")==target["name"]
    defs=nodes(ast(target["path"],root,facts),Prism::DefNode).select { _1.name.to_s==name && _1.receiver&.slice=="self" }
    return unless defs.one? && defs.first.body.body.one?
    query=defs.first.body.body.first
    return unless Prism::CallNode === query && query.name==:where && !query.receiver && !query.block && query.arguments
    via=[ds.first.slice,defs.first.slice]
  end
  return unless assoc["collection"] && !assoc["held"] && assoc["extensions"].empty? && !assoc["scoped"]
  {association:assoc,via:,seed:types["method_decls"],write:targets.first.slice}
end

def relation_exit(n,sites,root,facts,decls)
  return unless n.parameters&.requireds&.one? && n.parameters.keywords.size==2
  var=n.parameters.requireds.first.name.to_s
  branch,last=n.body.body
  return unless n.body.body.size==2 && last.slice==var && Prism::IfNode === branch && Prism::IfNode === branch.subsequent
  other=branch.subsequent
  return unless Prism::ElseNode === other.subsequent
  return unless [branch.predicate.slice,other.predicate.slice]==n.parameters.keywords.map { _1.name.to_s }
  arms=[branch,other,other.subsequent].map do |arm|
    arm.statements.body.map do |assignment|
      return unless Prism::LocalVariableWriteNode === assignment && assignment.name.to_s==var
      expr=assignment.value
      return unless Prism::CallNode === expr && expr.receiver&.slice==var && !expr.safe_navigation? && !expr.block
      return if expr.name==:where && !expr.arguments
      expr.name
    end
  end
  return unless arms==[[:where,:order],[:where,:order,:reverse],[:order]]
  origins=sites.map { relation_origin(_1,root,facts,decls) }
  return if origins.any?(&:nil?)
  arrays=origins.map { "::Array[::#{_1.dig(:association,'model')}]" }.uniq
  [var,["::ActiveRecord::Relation",*arrays],{arms:,origins:}]
end

root,prefix,saved,prior,report,dest=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
rows=JSON.parse(File.read(prefix+".json"))
decls=JSON.parse(File.read(report))["files"].flat_map do |f|
  Array(f["calls"]).map { |c| [[f["path"],c.dig("start","line"),c.dig("start","column"),c["method_name"]],c] }
end.to_h
trees=Dir.glob("app/controllers/**/*.rb",base:root).to_h { [_1,ast(_1,root,facts)] }
sites=Hash.new { |h,k| h[k]=[] }
trees.each do |file,tree|
  nodes(tree,Prism::DefNode).each do |method|
    nodes(method,Prism::CallNode).each { |n| sites[n.name.to_s] << [n,file,method] }
  end
end
FileUtils.cp_r(prior,dest)
changes=rows.filter_map do |r|
  next unless r["match"] && r["hosts"].any?
  name=r["name"]
  owner=r["owner"]
  next if r["hosts"].any? { |h| facts["controllers"].find { _1["name"]==h }["actions"].include?(name) }
  calls=sites[name]
  next if calls.empty?
  key=owner+"#"+name
  keys=calls.map { |n,f,_| [f,n.location.start_line,n.location.start_column,name] }
  next unless keys.tally==decls.select { |_,c| c["method_decls"]==[key] }.keys.tally
  next unless calls.all? { |n,_,_| !n.receiver && !n.block && n.arguments }
  n=nodes(trees.fetch(r["path"]),Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
  next unless n.parameters && !n.receiver
  path="#{dest}/#{r['file']}"
  text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r['file']}")
  candidates=text.lines.select { _1.match?(/^  (?:private )?def #{Regexp.escape(name)}: /) }
  next unless candidates.one?
  old=candidates.first
  line=old.dup
  proof={}
  if n.parameters.requireds.one? && calls.all? { _1.first.arguments.arguments.first.slice=="params" }
    var=n.parameters.requireds.first.name
    line.sub!("(untyped #{var})","(::ActionController::Parameters #{var})")
    line.sub!("(untyped #{var},","(::ActionController::Parameters #{var},")
    proof[:params]=true
  elsif (solution=relation_exit(n,calls,root,facts,decls))
    var,types,proof=solution
    line.sub!("(untyped #{var},","(::ActiveRecord::Relation #{var},")
    line.sub!(/ -> untyped$/," -> (#{types.join(' | ')})")
  end
  n.parameters.keywords.grep(Prism::OptionalKeywordParameterNode).each do |kw|
    values=[kw.value]
    closed=calls.all? do |call,_,_|
      args=call.arguments.arguments
      next false if args.any? { Prism::SplatNode === _1 }
      args.grep(Prism::KeywordHashNode).all? do |h|
        h.elements.all? do |e|
          next false unless Prism::AssocNode === e && Prism::SymbolNode === e.key
          values << e.value if e.key.unescaped==kw.name.to_s
          true
        end
      end
    end
    next unless closed
    type=if values.all? { Prism::TrueNode === _1 || Prism::FalseNode === _1 }
      "bool"
    elsif values.all? { Prism::StringNode === _1 }
      "::String"
    elsif ENV["TEST_INTEGER"] && values.all? { Prism::IntegerNode === _1 }
      "::Integer"
    end
    next unless type && line.sub!("?#{kw.name}: untyped","?#{kw.name}: #{type}")
    proof[kw.name]=values.map(&:slice)
  end
  next if line==old
  text.sub!(old,line)
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","path","sha","byte","hosts").merge(keys:,proof:,old:,line:)
end
p changes.map { [_1["name"],_1[:keys].size] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  calls:Digest::SHA256.file(report).hexdigest,assumptions:["closed non-action controller calls; no outside, reflective, inherited alternate, or template entries",
    "ordinary params, delegation, Array reverse via relation records and stable ivar bindings; no hidden mutations"]}))
