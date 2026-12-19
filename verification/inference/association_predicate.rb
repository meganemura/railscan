# frozen_string_literal: true
require_relative "aligned_exit"

module AssociationPredicate
  module_function
  def call?(v,name=nil)
    Prism::CallNode === v && (!name || v.name==name) && !v.safe_navigation? && !v.block && !v.arguments
  end
  def derive(fn,defs,index,contracts)
    return unless !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    expr = fn.body.body.first
    return unless Prism::OrNode === expr && call?(expr.left,:empty?)
    reader = expr.left.receiver
    return unless call?(reader) && !reader.receiver
    test = expr.right
    return unless Prism::CallNode === test && test.name==:before? && !test.safe_navigation? && !test.block && test.arguments&.arguments&.one?
    stamp = test.receiver
    return unless call?(stamp) && call?(stamp.receiver,:last)
    last = stamp.receiver
    return unless call?(last.receiver,reader.name) && !last.receiver.receiver
    threshold = test.arguments.arguments.first
    return unless call?(threshold,:ago) && Prism::ConstantReadNode === threshold.receiver
    writes = defs.grep(Prism::ConstantWriteNode).select { _1.name==threshold.receiver.name }
    return unless writes.one? && call?(writes.first.value) && %i[minutes hours seconds].include?(writes.first.value.name) &&
      Prism::IntegerNode === writes.first.value.receiver
    first = AlignedExit.lookup(reader,index)
    return unless first && first==AlignedExit.lookup(last.receiver,index)
    decl,proxy = first
    return unless proxy.match?(/\A::[A-Z]\w*::ActiveRecord_Associations_CollectionProxy\z/)
    model = proxy.delete_suffix("::ActiveRecord_Associations_CollectionProxy")
    return unless AlignedExit.lookup(last,index)==[proxy+"#last","(#{model} | nil)"]
    keys = [AlignedExit.key(decl),AlignedExit.key(proxy+"#last")]
    names = [model.delete_prefix("::"),model.delete_prefix("::")+"::_Record"]
    fields = names.map { [_1,"instance",stamp.name.to_s] }.select { contracts.key?(_1) }
    return unless fields.one? && contracts[fields.first][:types].uniq==["::ActiveSupport::TimeWithZone"]
    optional = [names.first+"::_Unsaved","instance",stamp.name.to_s]
    return unless contracts.dig(optional,:types)&.uniq==["::ActiveSupport::TimeWithZone?"]
    {duration:writes.first.slice,edges:(keys+fields+[optional]).map { |key| {dispatch:key,contract:contracts.fetch(key)} },
     rule:"CollectionProxy#empty? yields bool. Last or timestamp may be nil even after a false guard; failed dereferences escape. Normal TimeWithZone#before? yields bool."}
  end
end

if $PROGRAM_NAME == __FILE__
  app,dir,ledger,aligned,path,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  src = File.read(File.join(app,path))
  rows = JSON.parse(File.read(aligned)).select { _1["path"]==path }
  raise unless rows.one? && rows.first["sha"]==data["sources"].fetch(path) && Digest::SHA256.hexdigest(src)==rows.first["sha"]
  pairs = rows.first["pairs"]
  raise unless pairs.map(&:first).uniq.size==pairs.size
  index = AlignedExit.index(pairs)
  tree = Prism.parse(src)
  raise unless tree.success?
  mod = tree.value.statements.body.first
  owner = mod.constant_path.slice
  defs = mod.body.body
  fns = defs.grep(Prism::DefNode).reject(&:receiver)
  raise unless fns.map(&:name).uniq.size == fns.size
  contracts = AlignedExit.contracts(dir)
  known = {}
  fns.each do |fn|
    proof = AssociationPredicate.derive(fn,defs,index,contracts)
    known[fn.name] = proof if proof
  end
  raise if known.empty?
  fns.each do |fn|
    next unless Prism::StatementsNode === fn.body && fn.body.body.one? && Prism::AndNode === (expr=fn.body.body.first)
    rhs = expr.right
    next unless AssociationPredicate.call?(rhs) && !rhs.receiver && known.key?(rhs.name)
    next unless expr.left.slice.match?(/\A\w+\?\(\w+\)\z/) && AlignedExit.lookup(expr.left,index)==["::#{owner}##{expr.left.name}","bool"]
    site = [rhs.location.start_offset,rhs.location.end_offset,rhs.name.to_s]
    _,a,b = pairs.find { _1.first==site }
    next unless [a,b].all? { _1 && _1["kind"]=="typed" && _1["method_decls"]==["::#{owner}##{rhs.name}"] }
    known[fn.name] = {edges:[expr.left,rhs].map { {dispatch:[owner,"instance",_1.name.to_s]} },rule:"bool && bool: false on skip, RHS on evaluation"}
  end
  sig = File.read(File.join(dir,rel))
  known.each do |name,proof|
    key = [owner,"instance",name.to_s]
    lines = sig.lines.map(&:chomp).select { _1.start_with?("  private def #{name}: ") && _1.end_with?(" -> untyped") }
    raise unless lines.one?
    old = lines.first
    entry = data["evidence"].find { _1["key"]==key }
    unless entry
      entry = {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>old,"origin"=>{}}
      data["evidence"] << entry
    end
    raise unless old==entry["after"]
    entry["after"] = old.delete_suffix("untyped")+"bool"
    entry["origin"]["normal"] = proof.merge(path:,assumes:"ordinary Rails proxy, timestamp, duration and comparison semantics; no custom nil methods. Withdraw on lookup, source or column change.")
    sig = sig.sub(old,entry["after"])
    puts entry["after"]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
