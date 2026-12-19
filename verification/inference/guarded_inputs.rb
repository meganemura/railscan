# frozen_string_literal: true
require_relative "aligned_exit"

module GuardedInputs
  module_function

  def seed(node, parent, calls, contracts)
    return {type:"::Symbol", rule:"literal"} if Prism::SymbolNode === node
    return unless Prism::LocalVariableReadNode === node
    send = parent[node]
    stmt = parent[send]
    guard = parent[stmt]
    return unless Prism::IfNode === guard && guard.statements.equal?(stmt) && stmt.body.first.equal?(send)
    write = guard.predicate
    return unless Prism::LocalVariableWriteNode === write && write.name == node.name && write.depth == node.depth
    witness = AlignedExit.witness(write.value,calls,contracts) or return
    match = /\A\((::[A-Z]\w*(?:::[A-Z]\w*)*) \| nil\)\z/.match(witness[:type]) or return
    {type:match[1], rule:"truthy assignment dominates first send", witness:, guard:write.location.start_offset}
  end

  def infer(tree, owner, name, pairs, contracts, texts)
    parent = {}
    queue = [tree]
    queue.each { |n| n.compact_child_nodes.each { |c| parent[c]=n; queue << c } }
    defs = queue.grep(Prism::DefNode).select { _1.name.to_s == name }
    return unless defs.one? && !defs.first.receiver
    args = defs.first.parameters
    return unless args && args.compact_child_nodes.one? && Prism::RequiredParameterNode === args.requireds.first
    sends = queue.grep(Prism::CallNode).select { _1.name.to_s == name }
    return if sends.empty?
    # Overcount comments and literal/reflection references instead of dropping possible callers.
    token = /(?<![[:alnum:]_])#{Regexp.escape(name)}(?![[:alnum:]_])/
    return unless texts.sum { _1.scan(token).length } == sends.size + 1
    calls = AlignedExit.index(pairs)
    rows = sends.map do |n|
      return if n.receiver || n.block || !n.arguments&.arguments&.one?
      key = [n.location.start_offset,n.location.end_offset,name]
      hits = pairs.select { |k,*| k == key }
      return unless hits.one? && hits.first.drop(1).all? { _1["kind"] == "typed" && _1["method_decls"] == ["::#{owner}##{name}"] }
      arg = n.arguments.arguments.first
      parent[arg] = n
      row = seed(arg,parent,calls,contracts) or return
      row.merge(site:key)
    end
    return unless rows.map { _1[:type] }.uniq.one?
    {param:args.requireds.first.name.to_s, type:rows.first[:type], rows:}
  end
end

if $PROGRAM_NAME == __FILE__
  root,app,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  contracts = AlignedExit.contracts(File.join(root,"sig/sigfactory"))
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.include?("/concerns/")
    rel = path.split("/concerns/").last.sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    raise unless data["sources"][path] == row["sha"]
    tree = Prism.parse(texts.fetch(path))
    next unless tree.success? && tree.value.statements.body.one?
    mod = tree.value.statements.body.first
    next unless Prism::ModuleNode === mod
    owner = mod.constant_path.slice.delete_prefix("::")
    sig = File.read(file)
    next unless sig.match?(/^module ::#{Regexp.escape(owner)}(?: |$)/)
    sig.scan(/^  private def (\w+[?!]?): (\(untyped (\w+)\) .*)$/).each do |name,old,param|
      key = [owner,"instance",name]
      next unless contracts.fetch(key)[:types].one?
      proof = GuardedInputs.infer(mod,owner,name,row["pairs"],contracts,texts.values)
      next unless proof && proof[:param]==param
      fresh = old.sub("untyped ",proof[:type]+" ")
      entry = data["evidence"].find { _1["key"] == key }
      next if entry && entry["after"] != old
      unless entry
        entry = {"key"=>key,"boot"=>data["boot"],"before"=>old,"origin"=>{"edges"=>[]}}
        data["evidence"] << entry
      end
      entry["after"] = fresh
      entry["origin"]["private_input"] = proof.merge(path:, alignment:Digest::SHA256.file(aligned).hexdigest,
        assumes:"all private callers inventoried, no dynamic callbacks, aliases, reflection, nonlocal writes or redefinition; rebuild on source, dispatch or contract change")
      sig = sig.sub("  private def #{name}: #{old}","  private def #{name}: #{fresh}")
      dst = File.join(out,rel)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,sig)
      p [key,fresh]
    end
  end
  File.write(out+".json",JSON.generate(data))
end
