# frozen_string_literal: true
require_relative "aligned_exit"
module AssociationLookupExit
  module_function
  def chain(node)
    return unless Prism::CallNode === node && !node.safe_navigation? && !node.block
    case node.name
    when :find
      args = node.arguments&.arguments
      return unless args&.one? && args.first.slice.match?(/\Aparams\[:\w+\]\z/)
    when :last
      return if node.arguments
    else
      return
    end
    parts = []
    recv = node.receiver
    while Prism::CallNode === recv
      return if recv.block || recv.arguments || recv.safe_navigation? || !recv.receiver
      parts.unshift(recv.name.to_s)
      recv = recv.receiver
    end
    return unless parts.any? && (Prism::ConstantReadNode === recv || Prism::InstanceVariableReadNode === recv)
    [recv.slice,parts,node.name.to_s,node.location.start_offset]
  end

  def writes(fn)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    node = fn.body.body.first
    if Prism::IfNode === node
      return unless node.predicate.slice.match?(/\Aparams\[:\w+\] == "\w+"\z/) && Prism::ElseNode === node.subsequent
      branches = [node.statements,node.subsequent.statements]
      return unless branches.all? { _1&.body&.one? }
      nodes = branches.map { _1.body.first }
    else
      nodes = [node]
    end
    return unless nodes.all? { Prism::InstanceVariableWriteNode === _1 } && nodes.map(&:name).uniq.one?
    paths = nodes.map { chain(_1.value) }
    return if paths.any?(&:nil?) || paths.map { _1.take(2) }.uniq.size != 1
    [nodes.first.name.to_s,paths]
  end

  def resolve(root,parts,kind,contracts)
    edges = []
    current = root
    parts.each do |method|
      keys = [current,current+"::_Record"].map { [_1,"instance",method] }.select { contracts.key?(_1) }
      return unless keys.one?
      decl = contracts.fetch(keys.first)
      return unless decl[:types].uniq.one?
      edges << {dispatch:keys.first,contract:decl}
      current = decl[:types].first.delete_prefix("::")
    end
    match = current.match(/\A(\w+)::ActiveRecord_(?:Associations_CollectionProxy|Relation)\z/) or return
    model = "::"+match[1]
    key = [current,"instance",kind]
    c = contracts[key] or return
    expected = kind=="find" ? [model,"::Array[#{model}]",model+"?"] : [model+"?","::Array[#{model}]"]
    return unless c[:types].uniq.sort == expected.sort
    edges << {dispatch:key,contract:c}
    [kind=="find" ? [model,"::Array[#{model}]"] : [model,"nil"],edges]
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,out,*premises = ARGV
  bindings = premises.to_h { _1.split('=',2) }
  data = JSON.parse(File.read(ledger))
  contracts = AlignedExit.contracts(dir)
  files = {}
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/controllers/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src)==sha
    tree = Prism.parse(src)
    raise path unless tree.success?
    mod = tree.value.statements.body.first
    next unless (Prism::ClassNode === mod || Prism::ModuleNode === mod) && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    rel = path.delete_prefix("app/controllers/").delete_prefix("concerns/").sub(/\.rb$/,".rbs")
    next unless File.file?(File.join(dir,rel))
    sig = File.read(File.join(dir,rel))
    mod.body.body.grep(Prism::DefNode).each do |fn|
      field,paths = AssociationLookupExit.writes(fn)
      next unless paths
      receiver,parts = paths.first
      binding = receiver.start_with?("@") ? receiver : receiver+"."+parts.first
      root = bindings[binding]
      next unless root && root.match?(/\A[A-Z]\w*\z/)
      parts = parts.drop(1) unless binding==receiver
      next if parts.empty? || [Array,NilClass].any? { _1.public_method_defined?(parts.first) }
      results = paths.map { |_,_,kind,_| AssociationLookupExit.resolve(root,parts,kind,contracts) }
      next if results.any?(&:nil?)
      key = [owner,"instance",fn.name.to_s]
      next if data["evidence"].any? { _1["key"]==key }
      old = "  private def #{fn.name}: () ?{ (?) -> untyped } -> untyped"
      next unless sig.lines.map(&:chomp).count(old)==1
      types = results.flat_map(&:first).uniq
      fresh = old.delete_suffix("untyped")+"("+types.join(" | ")+")"
      sig = sig.sub(old,fresh)
      files[rel] = sig
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>fresh,"origin"=>{
        path:,field:,paths:,root:,binding:,edges:results.flat_map(&:last).uniq,
        assumes:"ordinary callback bindings and current context restricted to stated model, nil or array; nil/array lack association and cannot return normally. Standard single primary key, no custom find/last, no block. Preserve scalar and array request alternatives. Revoke on binding, schema, callback, lookup or source change."}}
      p [owner,fresh]
    end
  end
  raise if files.empty? || File.exist?(out)
  files.each do |rel,sig|
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
