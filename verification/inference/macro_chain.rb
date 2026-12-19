# frozen_string_literal: true
require_relative "aligned_exit"

module MacroChain
  module_function
  def bind(fn,site)
    return unless !site.receiver && !site.block && fn.name==site.name && !fn.receiver
    params = fn.parameters
    return unless params && params.compact_child_nodes.all? { |n| Prism::RequiredParameterNode === n || Prism::RequiredKeywordParameterNode === n }
    args = site.arguments.arguments.dup
    kw = Prism::KeywordHashNode === args.last ? args.pop.elements : []
    return unless args.size==params.requireds.size && args.all? { Prism::SymbolNode === _1 }
    return unless kw.all? { |e| Prism::AssocNode === e && Prism::SymbolNode === e.key && Prism::SymbolNode === e.value }
    return unless kw.map { _1.key.unescaped }.sort==params.keywords.map { _1.name.to_s }.sort
    params.requireds.zip(args).to_h { |p,a| [p.name,a.unescaped] }.merge(kw.to_h { |e| [e.key.unescaped.to_sym,e.value.unescaped] })
  end

  def chain(node,bindings)
    steps = []
    while Prism::CallNode === node && !node.block && !node.safe_navigation?
      args = node.arguments&.arguments || []
      if node.name==:send
        return unless args.one? && Prism::LocalVariableReadNode === args.first && bindings.key?(args.first.name)
        steps.unshift([bindings.fetch(args.first.name),0])
      else
        return unless args.empty? || (args.one? && Prism::SelfNode === args.first)
        steps.unshift([node.name.to_s,args.size])
      end
      node = node.receiver
    end
    steps if !node && !steps.empty?
  end

  def reduce(steps,types,contracts,model)
    current = model
    edges = []
    steps.each_with_index do |(name,arity),i|
      recv = current.delete_suffix("?")
      key = [recv.delete_prefix("::"),"instance",name]
      if i.zero? && arity.zero? && types.key?(name)
        current = types.fetch(name)
        edges << [key,"local",current]
        next
      end
      candidates = if i.zero?
        ["::_Record","::_Unsaved"].map { |suffix| contracts[[model.delete_prefix("::")+suffix,"instance",name]] }
      else
        [contracts[key]]
      end
      return if candidates.any?(&:nil?)
      observed = candidates.flat_map { _1[:types] }
      if recv==model+"::ActiveRecord_Relation" && name=="excluding" && arity==1
        current = recv
      elsif i.zero? && arity.zero? && observed.size==2 && observed.first+"?"==observed.last
        current = observed.last
      elsif recv==model+"::ActiveRecord_Relation" && %w[first last].include?(name) && arity.zero? && observed==[model+"?","::Array[#{model}]"]
        current = model+"?"
      elsif observed==[model+"::ActiveRecord_Relation"] || observed==[model+"::ActiveRecord_Associations_CollectionProxy"]
        current = observed.first
      else
        return
      end
      edges << [key,candidates.flat_map { _1[:sources] },current]
    end
    [current,edges]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,aligned,boot,concern,host,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  defs = JSON.parse(File.read(boot)).fetch("namespaces")
  mod,cls = [concern,host].map do |path|
    src = File.read(File.join(app,path))
    tree = Prism.parse(src)
    raise unless tree.success? && tree.value.statements.body.one? && data["sources"][path]==Digest::SHA256.hexdigest(src)
    tree.value.statements.body.first
  end
  owner = mod.constant_path.slice
  model = cls.constant_path.slice
  hosts = defs.select { _1["includes"]&.include?(owner) }
  raise unless hosts.map { _1["name"] }==[model] && hosts.first["extends"].include?(owner+"::ClassMethods")
  model = "::"+model
  rows = JSON.parse(File.read(aligned)).select { _1["path"]==host }
  raise unless rows.one? && rows.first["sha"]==data["sources"][host]
  calls = AlignedExit.index(rows.first["pairs"])
  contracts = AlignedExit.contracts(dir)
  group = mod.body.body.grep(Prism::CallNode).select { _1.name==:class_methods }
  raise unless group.one?
  fn, *rest = group.first.block.body.body
  raise unless rest.empty? && Prism::DefNode === fn
  sites = cls.body.body.grep(Prism::CallNode).select { _1.name==fn.name }
  raise unless sites.one? && AlignedExit.lookup(sites.first,calls)&.first=="::#{owner}::ClassMethods##{fn.name}"
  bindings = MacroChain.bind(fn,sites.first) or raise
  data.fetch("sources").each do |path,sha|
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==sha
    raise path unless src.scan(Regexp.new(Regexp.escape(fn.name.to_s))).size==([host,concern].include?(path) ? 1 : 0)
  end
  types = {}
  files = {}
  class_rel = concern.delete_prefix("app/models/concerns/").delete_suffix(".rb")
  rel = class_rel+"/class_methods.rbs"
  old = File.read(File.join(dir,rel))
  line = old.lines.find { _1.start_with?("  def #{fn.name}: ") }.chomp
  raise unless line.split(" -> ").first.scan("untyped").size==bindings.size
  fresh = line.sub(/\A.*?\) /) { _1.gsub("untyped","::Symbol") }
  files[rel] = old.sub(line) { fresh }
  proof = {bindings:,host:,concern:,macro:fn.name,offset:sites.first.location.start_offset,
    assumes:"unique ordinary host, closed macro sites and captures, no later override, standard scope and excluding; nil receiver raises on association lookup. Revoke on any source, host, contract or dispatch change."}
  add = lambda do |o,n,b,a,edges|
    key = [o,"instance",n]
    raise if data["evidence"].any? { _1["key"]==key }
    data["evidence"] << {key:,boot:data["boot"],before:b,after:a,origin:proof.merge(edges:)}
    puts a
  end
  add.call(owner+"::ClassMethods",fn.name.to_s,line,fresh,[])
  body = fn.body.body.dup
  privacy = body.pop
  raise unless Prism::CallNode === privacy && privacy.name==:private && !privacy.receiver
  private_names = privacy.arguments.arguments.map(&:unescaped)
  candidates = body.map do |n|
    raise unless Prism::CallNode === n && n.name==:define_method && !n.receiver && n.arguments.arguments.one? &&
      Prism::SymbolNode === n.arguments.arguments.first && !n.block.parameters && n.block.body.body.one?
    name = n.arguments.arguments.first.unescaped
    raise unless private_names.include?(name) && hosts.first["defined_methods"].any? { _1["name"]==name && _1["visibility"]=="private" && _1["parameters"].empty? }
    [model.delete_prefix("::"),host.delete_prefix("app/models/").sub(/\.rb$/,".rbs"),name,n.block.body.body.first,bindings]
  end
  mod.body.body.grep(Prism::DefNode).each do |f|
    next if f.receiver || f.parameters || !(Prism::StatementsNode === f.body) || !f.body.body.one?
    candidates << [owner,class_rel+".rbs",f.name.to_s,f.body.body.first,{}]
  end
  loop do
    count = types.size
    candidates.each do |o,r,n,node,env|
      next if types.key?(n)
      chain = MacroChain.chain(node,env) or next
      type,edges = MacroChain.reduce(chain,types,contracts,model)
      next unless type
      sig = files[r] || File.read(File.join(dir,r))
      lines = sig.lines.take_while { _1.chomp!="end" }.map(&:chomp).grep(/^  (?:private )?def #{Regexp.escape(n)}: \(\).* -> untyped$/)
      next unless lines.one?
      before = lines.first
      after = before.delete_suffix("untyped")+type
      add.call(o,n,before,after,edges)
      files[r] = sig.sub(before) { after }
      types[n] = type
    end
    break if count==types.size
  end
  raise if File.exist?(out)
  files.each do |r,sig|
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,r)))
    File.write(File.join(out,r),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
