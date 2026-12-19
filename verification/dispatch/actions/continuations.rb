require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"

def nodes(n,kind)
  out=[]
  n.breadth_first_search { |x| out << x if kind === x; false }
  out
end

def chain(n)
  ops=[]
  while Prism::CallNode === n && n.receiver && !n.safe_navigation?
    ops.unshift(n)
    n=n.receiver
  end
  [n,ops]
end

def around(method,klass,c,models,folder)
  return unless Prism::StatementsNode === method.body
  *prefix,send=method.body.body
  return unless Prism::CallNode === send && !send.arguments && !send.block && !send.safe_navigation? && Prism::InstanceVariableReadNode === send.receiver
  return unless Prism::YieldNode === prefix.last && !prefix.last.arguments && prefix.size>=2
  assign=prefix[-2]
  return unless Prism::InstanceVariableWriteNode === assign && assign.name==send.receiver.name
  base,ops=chain(assign.value)
  return unless Prism::ConstantReadNode === base && ops.map(&:name)==[:where,:first_or_initialize] && ops.none?(&:block)
  model=models[base.slice]
  return unless model
  registrations=klass.body.body.grep(Prism::CallNode).select { |x| x.name==:around_action && x.arguments&.arguments&.first&.slice==":"+method.name.to_s }
  return unless registrations.one?
  opts=registrations.first.arguments.arguments.last
  return unless Prism::KeywordHashNode === opts
  only=opts.elements.find { _1.key.slice=="only:" }
  return unless only && Prism::ArrayNode === only.value && only.value.elements.any?
  entries=only.value.elements.map { _1.unescaped }
  return unless (entries-c["actions"]).empty?
  entries.each do |name|
    target=klass.body.body.grep(Prism::DefNode).find { _1.name.to_s==name }
    return unless target && c.dig("defined",name,"line")==target.location.start_line
    return if target.breadth_first_search { |x| x.type.to_s.start_with?("instance_variable_") && x.type!=:instance_variable_read_node && x.respond_to?(:name) && x.name==assign.name }
  end
  return if method.breadth_first_search { |x| Prism::ReturnNode === x }
  file="#{folder}/"+model["path"].delete_prefix("app/models/").sub(/\.rb$/, ".rbs")
  decl=RBS::Parser.parse_signature(File.read(file)).last.find { _1.name.to_s=="::"+base.slice }
  ms=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name==send.name }
  return unless ms.one? && ms.first.overloads.one?
  ret=ms.first.overloads.first.method_type.type.return_type.to_s
  return if ret.include?("untyped")
  [ret,{rule:"around",registration:registrations.first.slice,entries:,binding:assign.slice,yield_offset:prefix.last.location.start_offset,
    continuation:send.slice,callee:ms.first.location.source,signature:Digest::SHA256.file(file).hexdigest}]
end

def group_filter(method,text)
  body=method.body
  return unless Prism::BeginNode === body && !body.ensure_clause && !body.else_clause
  statements=body.statements.body
  last=statements.last
  return unless Prism::InstanceVariableWriteNode === last
  writes=nodes(body,Prism::InstanceVariableWriteNode).select { _1.name==last.name }.sort_by { _1.location.start_offset }
  return unless writes.size==3 && writes.first.value.slice=="{}" && writes.last==last
  source,ops=chain(writes[1].value)
  return unless ops.map(&:name)==[:split,:select,:map,:map,:group_by,:transform_values]
  return unless Prism::ParenthesesNode === source && nodes(source,Prism::CallNode).count { _1.name==:read && _1.receiver&.slice=="File" }==2
  return unless ops[2].block.body.slice.match?(/\Ait\.delete_prefix\("[^"]*"\)\.delete_suffix\("[^"]*"\)\z/) &&
    ops[3].block.body.slice.match?(/\Ait\.split\("[^"]*"\)\z/)
  group=ops[4].block.body.body.first
  return unless Prism::CallNode === group && !group.receiver && text.match?(/^  private def #{Regexp.escape(group.name.to_s)}: .* -> ::String$/)
  return unless ops[5].block.body.slice.match?(/\A\w+\.map\(&:first\)\.uniq\.sort_by /)
  original,filter=chain(last.value)
  return unless original.slice==last.name.to_s && filter.map(&:name)==[:transform_values,:reject] &&
    filter.first.block.body.slice.match?(/\A\w+\.select /)
  rescues=[]
  arm=body.rescue_clause
  while arm
    tail=arm.statements.body.last
    return unless Prism::CallNode === tail && tail.name==:[]= && Prism::StringNode === tail.arguments.arguments.last
    rescues << arm.exceptions.map(&:slice)
    arm=arm.subsequent
  end
  return unless rescues.any? && nodes(body,Prism::ReturnNode).all? { !_1.arguments } && nodes(body,Prism::BreakNode).empty?
  ["(::Hash[::String, ::Array[::String?]] | ::String | nil)",{rule:"group_filter",writes:writes.map { _1.location.start_offset },
    key:group.name,rescues:,nil:"bare return; empty split may supply nil to first"}]
end

root,prefix,saved,prior,dest=ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
models=facts["models"].to_h { [_1["name"],_1] }
folder="#{saved}/full/sig/sigfactory"
added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
  hash_union="::Hash[::String, untyped] | ::Hash[untyped, untyped] | ::String | nil"
  next unless ["untyped",hash_union].include?(r["old"]) && r["match"] && r["hosts"]==[r["owner"]]
  path="#{dest}/#{r["file"]}"
  text=File.read(File.exist?(path) ? path : "#{folder}/#{r["file"]}")
  previous=r["old"]==hash_union ? "(#{hash_union})" : "untyped"
  pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )#{Regexp.escape(previous)}$/
  next unless text.scan(pattern).one?
  src=File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  klass=nodes(Prism.parse(src).value,Prism::ClassNode).find { "::"+_1.constant_path.slice==r["owner"] }
  next unless klass
  n=nodes(klass,Prism::DefNode).find { _1.name_loc.start_offset==r["byte"] }
  c=facts["controllers"].find { _1["name"]==r["owner"] }
  type,dep=around(n,klass,c,models,folder)||group_filter(n,text)
  next unless type && ENV["WITHOUT_RULE"]!=dep[:rule]
  text.sub!(pattern) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("path","sha","owner","name","byte").merge(type:,dep:)
end
p added.map { [_1["owner"],_1["name"],_1[:type]] }
File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["normal Rails yield only; no hidden writes to receiver, callback bypass or nonlocal break",
    "ordinary String, Array, Hash and Enumerable, stable saved model and helper signatures"]}))
