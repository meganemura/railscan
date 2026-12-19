# frozen_string_literal: true
require_relative "aligned_exit"
module TransactionTail
  module_function
  def straight?(node)
    q = [node]
    q.each do |n|
      case n
      when Prism::CallNode
        return false if n.block
      when Prism::ArgumentsNode, Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode,
           Prism::SymbolNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::StatementsNode,
           Prism::StringNode, Prism::IntegerNode, Prism::HashNode
      else
        return false
      end
      q.concat(n.compact_child_nodes)
    end
    true
  end

  def derive(src,pairs)
    tree = Prism.parse(src)
    return unless tree.success? && pairs.map(&:first).uniq.size == pairs.size
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    calls = pairs.to_h { |k,a,b| [k,[a,b]] }
    resolve = lambda do |node|
      next unless Prism::CallNode === node && !node.receiver
      site = [node.location.start_offset,node.location.end_offset,node.name.to_s]
      a,b = calls[site]
      next unless a && b && a["kind"]=="typed" && a["method_decls"]&.one? &&
        a.values_at("kind","method_decls","return_type")==b.values_at("kind","method_decls","return_type")
      {site:,dispatch:AlignedExit.key(a["method_decls"].first),observed:a["return_type"]}
    end
    fns = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless fns.map(&:name).uniq.size == fns.size
    tails = {}
    joins = {}
    fns.each do |fn|
      next unless Prism::StatementsNode === fn.body && fn.body.body.one?
      next unless fn.parameters&.compact_child_nodes&.all? { |p| Prism::RequiredParameterNode === p ||
        (Prism::OptionalKeywordParameterNode === p && straight?(p.value)) }
      node = fn.body.body.first
      if Prism::CallNode === node && node.name == :transaction && !node.arguments && Prism::BlockNode === node.block && !node.block.parameters
        tx = resolve.call(node)
        next unless tx && tx[:dispatch]==["ActiveRecord::Transactions","instance","transaction"]
        body = node.block.body
        next unless Prism::StatementsNode === body && straight?(body)
        tail = resolve.call(body.body.last)
        next unless tail && tail[:observed]=="true" && tail[:dispatch].last=="update!"
        tails[fn.name.to_s] = [tx,tail]
      elsif Prism::IfNode === node && Prism::ElseNode === node.subsequent && straight?(node.predicate)
        arms = [node.statements,node.subsequent.statements]
        next unless arms.all? { |arm| arm&.body&.one? && straight?(arm) }
        joins[fn.name.to_s] = arms.map { resolve.call(_1.body.first) }
      end
    end
    joins.select! { |_,arms| arms.all? { |e| e && e[:dispatch].take(2)==[owner,"instance"] && tails.key?(e[:dispatch].last) } }
    [owner,tails.merge(joins)]
  end
end

if $PROGRAM_NAME == __FILE__
  app,dir,ledger,aligned,path,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  src = File.read(File.join(app,path))
  sha = Digest::SHA256.hexdigest(src)
  rows = JSON.parse(File.read(aligned)).select { _1["path"] == path }
  raise unless rows.one? && rows.first["sha"] == sha && data["sources"].fetch(path) == sha
  sig = File.read(File.join(dir,rel))
  owner,results = TransactionTail.derive(src,rows.first["pairs"])
  raise unless results&.any? && sig.include?("module ::#{owner} ")
  contracts = AlignedExit.contracts(dir)
  results.each do |name,edges|
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"] == key }
    edges.each do |e|
      next unless e[:dispatch].last == "update!"
      c = contracts.fetch(e[:dispatch])
      raise unless c[:types].uniq == ["true"]
      e[:contract] = c
    end
    lines = sig.lines.map(&:chomp).select { _1.include?(" def #{name}: ") && _1.end_with?(" -> untyped") }
    raise unless lines.one?
    old = lines.first
    fresh = old.delete_suffix("untyped")+"(true | nil)"
    sig = sig.sub(old,fresh)
    data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,edges:,
      assumes:"ordinary dispatch; transaction returns block result or nil for caught Rollback. Earlier expressions may raise, without adding another normal value. Revoke on contract, host, dispatch, or body change."}}
    p [name,fresh]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
