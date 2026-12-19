require_relative "forward_exit"

def model_body(root,facts,name,deps)
  return unless name.match?(/\A[A-Z]\w*\z/)
  path="app/models/"+name.gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rb"
  sha=facts.dig("inputs","files",path) or return
  src=File.binread("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==sha
  deps[path]=sha
  classes=all(Prism.parse(src).value,Prism::ClassNode).select { _1.constant_path.slice==name }
  classes.first.body if classes.one?
end

def branch(fn,root,facts)
  return unless Prism::StatementsNode===fn.body && all(fn,Prism::ReturnNode).empty? && all(fn,Prism::BreakNode).empty?
  tail=fn.body.body.last
  return unless Prism::IfNode===tail && !tail.subsequent && Prism::AndNode===tail.predicate
  inner=tail.statements.body.last
  return unless Prism::IfNode===inner && Prism::ElseNode===inner.subsequent
  iter=inner.statements.body.last
  other=inner.subsequent.statements.body.last
  return unless Prism::CallNode===iter && iter.name==:each && Prism::BlockNode===iter.block &&
    Prism::InstanceVariableWriteNode===other && Prism::CallNode===other.value && other.value.name==:new &&
    Prism::ConstantReadNode===other.value.receiver
  memo=iter.receiver
  return unless Prism::CallNode===memo && Prism::InstanceVariableReadNode===memo.receiver && memo.slice==tail.predicate.right.slice
  selector=inner.predicate
  return unless Prism::CallNode===selector && selector.name==:== && Prism::CallNode===selector.receiver &&
    selector.receiver.receiver&.slice==memo.receiver.slice && Prism::SymbolNode===selector.arguments.arguments.first
  writes=all(fn,Prism::InstanceVariableWriteNode).select { _1.name==memo.receiver.name }
  return unless writes.one? && Prism::CallNode===writes.first.value && writes.first.value.name==:new &&
    Prism::ConstantReadNode===writes.first.value.receiver
  deps={}
  wrapper=other.value.receiver.slice
  return unless model_body(root,facts,wrapper,deps)
  klass=writes.first.value.receiver.slice
  body=model_body(root,facts,klass,deps) or return
  defs=body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
  get=->(name){ list=defs[name]; list.first.body if list&.one? && Prism::StatementsNode===list.first.body }
  tag=selector.receiver.name
  field=:"@#{tag}"
  return if defs.key?(tag) || defs.key?(:"#{tag}=")
  return unless body.body.grep(Prism::CallNode).any? { |c| c.name==:attr_reader && c.arguments.arguments.any? { _1.slice==":"+tag.to_s } }
  init=get.call(:initialize) or return
  assignments=all(body,Prism::Node).select { |n| n.type.to_s.match?(/instance_variable_.*(write|target)_node/) && n.name==field }
  return unless assignments.one? && init.body.include?(assignments.first)
  reader=get.call(memo.name) or return
  op=reader.body.first
  return unless reader.body.one? && Prism::InstanceVariableOrWriteNode===op && Prism::CallNode===op.value
  compute=get.call(op.value.name) or return
  choice=compute.body.last
  return unless Prism::IfNode===choice && choice.predicate.slice==selector.slice.delete_prefix(memo.receiver.slice+".") &&
    choice.statements.body.one? && Prism::CallNode===choice.statements.body.first
  query=get.call(choice.statements.body.first.name) or return
  seed=query.body.first
  return unless Prism::LocalVariableWriteNode===seed && Prism::CallNode===seed.value && Prism::ConstantReadNode===seed.value.receiver
  model=seed.value.receiver.slice
  info=facts["models"].find { _1["name"]==model } or return
  return unless info["scopes"].include?(seed.value.name.to_s)
  chain=[]
  node=query.body.last
  while Prism::CallNode===node && !node.block && !node.safe_navigation?
    chain.unshift(node.name.to_s)
    node=node.receiver
  end
  return unless node&.slice==seed.name.to_s && chain.last=="to_a" && (chain[0...-1]-info["scopes"]-%w[limit offset]).empty?
  return unless all(query,Prism::LocalVariableWriteNode).count { _1.name==seed.name }==1
  stores=all(body,Prism::InstanceVariableWriteNode).select { _1.name==op.name }
  return unless stores.all? { Prism::NilNode===_1.value || Prism::CallNode===_1.value && _1.value.name==:none }
  exits=all(query,Prism::ReturnNode)
  return unless exits.all? do |ret|
    call=ret.arguments&.arguments&.first
    handler=get.call(call.name) if Prism::CallNode===call && !call.receiver
    handler && stores.include?(handler.body.last) && handler.body.last.value.name==:none
  end
  return unless all(compute,Prism::ReturnNode).all? { |n| stores.any? { |s| n.slice.include?(s.slice) && s.value.respond_to?(:name) && s.value.name==:none } }
  ["(::Array[::#{model}] | ::#{wrapper} | nil)",{deps:,condition:selector.slice,compute:choice.predicate.slice,
    memo:op.slice,stores:stores.map(&:slice),chain:,seed:seed.slice,invalid:exits.map { _1.location.start_offset },
    normal:["outer guard failed","each returns records, including empty none","constructor result"]}]
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest=ARGV
  raise if File.exist?(dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  FileUtils.cp_r(prior,dest)
  added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["old"]=="untyped" && r["match"] && r["hosts"]==[r["owner"]]
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    fn=Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode===n && n.name_loc.start_offset==r["byte"] }
    type,dep=branch(fn,root,facts)
    next unless type && ENV["REVOKE"]!="selector"
    path="#{dest}/#{r["file"]}"
    text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
    pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    text.sub!(pattern) { "#{$1}#{type}" }
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("owner","name","path","byte","sha").merge(type:,dep:)
  end
  p added
  File.write(dest+".json",JSON.pretty_generate({added:,verified:false,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["stable selector across all memo reads, fresh instance, ordinary constructor and accessors",
      "no hidden writes or nonlocal exits; scope chains preserve receiver model and none stays empty",
      "Array#each returns self and Relation#each delegates to records; empty array valid at either element type"]}))
end
