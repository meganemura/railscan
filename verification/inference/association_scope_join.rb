# frozen_string_literal: true
require_relative "aligned_exit"
module AssociationScopeJoin
  module_function
  def shape(src,default)
    tree = Prism.parse(src)
    return unless tree.success?
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    blocks = mod.body.body.grep(Prism::CallNode).select { _1.name==:class_methods && !_1.receiver && !_1.arguments }
    return unless blocks.one? && Prism::BlockNode === blocks.first.block && Prism::StatementsNode === blocks.first.block.body
    fns = blocks.first.block.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless fns.map(&:name).uniq.size==fns.size
    candidates = fns.filter_map do |f|
      param = f.parameters&.keywords&.first
      next unless Prism::OptionalKeywordParameterNode === param && param.value.slice==default &&
        f.parameters.compact_child_nodes==[param] && Prism::StatementsNode === f.body && f.body.body.one?
      [f.name.to_s,[param.name.to_s,f.body.body.first]]
    end.to_h
    rows = candidates.filter_map do |name,(arg,node)|
      next unless Prism::IfNode === node && node.predicate.slice=="#{arg}.present?" && Prism::ElseNode === node.subsequent
      a,b = [node.statements,node.subsequent.statements].map { |body| body.body.first if body&.body&.one? }
      next unless [a,b].all? { Prism::CallNode === _1 && !_1.receiver && !_1.arguments && !_1.block }
      other = a.name.to_s
      next if other==name || !candidates.key?(other)
      input,tail = candidates[other]
      match = tail.slice.match(/\A#{Regexp.escape(input)}\.(\w+)\.or\(#{Regexp.escape(b.name.to_s)}\)\.distinct\z/)
      next unless match && Prism::CallNode === tail
      [mod.constant_path.slice+"::ClassMethods",name,other,arg,input,match[1],b.name.to_s]
    end
    rows.first if rows.one?
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,boot,path,rel,binding,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  default,model = binding.split("=")
  texts = data["sources"].to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  owner,outer,inner,arg,input,association,scope = AssociationScopeJoin.shape(texts.fetch(path),default)
  raise unless owner
  hosts = JSON.parse(File.read(boot))["namespaces"].select { _1["extends"].include?(owner) }
  raise unless hosts.one?
  host = hosts.first["name"]
  names = [outer,inner]
  sites = []
  texts.each do |file,src|
    next unless names.any? { src.include?(_1) }
    raise file unless file.end_with?(".rb")
    tree = Prism.parse(src)
    raise file unless tree.success?
    q = [tree.value]
    q.each { q.concat(_1.compact_child_nodes) }
    q.grep(Prism::CallNode).each do |n|
      next unless names.include?(n.name.to_s)
      raise "explicit" if n.arguments || n.block
      sites << [file,n.location.start_offset,n.name.to_s]
    end
  end
  contracts = AlignedExit.contracts(dir)
  proxy = host+"::ActiveRecord_Associations_CollectionProxy"
  relation = "::"+host+"::ActiveRecord_Relation"
  edges = [[model,"instance",association],[proxy,"instance","or"],[host,"singleton",scope]].map.with_index do |key,i|
    c = contracts.fetch(key)
    raise unless c[:types].uniq == [i.zero? ? "::"+proxy : relation]
    {dispatch:key,contract:c}
  end
  sig = File.read(File.join(dir,rel))
  raise unless sig.lines.include?("module ::#{owner}\n")
  [[inner,input],[outer,arg]].each do |name,param|
    old = "  def #{name}: (?#{param}: untyped) ?{ (?) -> untyped } -> untyped"
    key = [owner,"instance",name]
    raise unless sig.lines.map(&:chomp).count(old)==1 && data["evidence"].none? { _1["key"]==key }
    fresh = old.delete_suffix("untyped")+relation
    fresh = fresh.sub(": untyped)",": ::#{model}?)") unless ENV["RETURN_ONLY"]
    deps = name==inner ? edges : [edges.last,{dispatch:[owner,"instance",inner]}]
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>fresh,"origin"=>{
      path:,binding:,sites:,edges:deps,assumes:"closed omitted-keyword callers, ordinary Current getter yields model or nil on each read independently. Nil cannot dispatch association. Standard distinct preserves model. Revoke on new input, host, scope, reader or dispatch change."}}
    sig = sig.sub(old,fresh)
    puts fresh
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
