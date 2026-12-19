require_relative "aligned_exit"

module FreshAssociation
  module_function
  def factory(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one? && fn.parameters&.requireds&.size==2
    item,params = fn.parameters.requireds.map(&:name)
    fn.body.slice.match(/\A(\w+)\.create! #{params}\.merge\((\w+): #{item}\)\z/)&.captures
  end

  def projection(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    get = fn.body.body.first
    return unless Prism::CallNode === get && !get.safe_navigation? && !get.arguments && !get.block
    call = get.receiver
    return unless Prism::CallNode === call && !call.safe_navigation? && !call.block &&
      Prism::LocalVariableReadNode === call.receiver && call.arguments&.arguments&.size==2
    ctor,fields = call.arguments.arguments
    return unless Prism::CallNode === ctor && ctor.name==:new && !ctor.block && !ctor.safe_navigation? &&
      Prism::ConstantReadNode === ctor.receiver && Prism::KeywordHashNode === fields
    return unless fields.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
    return if get.breadth_first_search { |n| %i[return_node block_node yield_node].include?(n.type) }
    [call.receiver.name.to_s,call.name.to_s,ctor.receiver.slice,get.name.to_s]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,boot,path,rel,out = ARGV
  d = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(boot).hexdigest==d["boot"]
  models = JSON.parse(File.read(boot))["models"].to_h { [_1["name"],_1] }
  read = lambda do |p|
    src = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(src)==d["sources"][p]
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.first
  end
  cls = read.call(path)
  sig = File.read(File.join(dir,rel))
  owner = cls.constant_path.slice
  methods = cls.body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression }
    .flat_map { _1.body.body.grep(Prism::DefNode) }
  rows = methods.filter_map { |fn| r=FreshAssociation.projection(fn); [fn,*r] if r }
  raise unless rows.one?
  fn,arg,method,type,reader = rows.first
  row = d["evidence"].find { _1["key"]==[owner,"singleton",fn.name.to_s] } or raise
  old = row["after"].chomp
  raise unless old.end_with?(" -> untyped") && sig.lines.one? { _1.end_with?("def self.#{fn.name}: "+old+"\n") }
  base = old[/\A\(::(\w+) #{arg},/,1] or raise
  parent = models.fetch(base)
  defs = read.call(parent.fetch("path")).body.body.grep(Prism::DefNode).select { _1.name.to_s==method && !_1.receiver }
  raise unless defs.one?
  collection,role = FreshAssociation.factory(defs.first)
  many = parent["associations"].find { _1["name"]==collection && _1["macro"]=="has_many" && !_1["held"] } or raise
  child = models.fetch(many["model"])
  ref = child["associations"].find { _1["name"]==role && _1["macro"]=="belongs_to" && !_1["held"] } or raise
  model = read.call(child["path"])
  raise unless model.body.body.any? { _1.slice.start_with?("delegated_type :#{role},") }
  raise unless models.key?(type) && type.downcase==reader
  contracts = AlignedExit.contracts(dir)
  edges = [[base,"instance",method],[child["name"]+"::_Record","instance",reader]]
  raise unless contracts.fetch(edges.first)[:types].uniq==["::"+child["name"]]
  child_sig = File.read(File.join(dir,child["path"].delete_prefix("app/models/").sub(/\.rb$/,".rbs")))
  raise unless child_sig.lines.count("  def #{reader}: () -> ::#{type}?\n")==1
  fresh = old.delete_suffix("untyped")+"::"+type
  row["after"] = fresh
  row["origin"]["fresh_association"] = {edges:,many:,ref:,factory:defs.first.location.start_offset,projection:fn.location.start_offset,
    assumes:"standard construction and Hash#merge; create! success retains exact delegated target through immediate read, no callbacks replacing it, reload, shadowing or concurrent invalidation; revoke on writer, association, dispatch or factory changes. No general nonnil reader."}
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  File.write(File.join(out,rel),sig.sub(old,fresh))
  File.write(out+".json",JSON.generate(d))
  puts fresh
end
