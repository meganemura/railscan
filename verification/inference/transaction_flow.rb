# frozen_string_literal: true
require_relative "aligned_exit"

# A bounded fragment of normal exits. A skipped modifier and a caught
# ActiveRecord::Rollback both contribute nil. Other exceptions propagate.
module TransactionFlow
  module_function
  # Even a typed outer call can be bypassed by a return in an argument block.
  def plain_arguments?(call)
    pending = call.arguments&.arguments.to_a.dup
    pending.each do |arg|
      case arg
      when Prism::CallNode
        return false if arg.block || arg.safe_navigation?
        pending << arg.receiver if arg.receiver
        pending.concat(arg.arguments&.arguments.to_a)
      when Prism::StringNode, Prism::IntegerNode, Prism::LocalVariableReadNode, Prism::SymbolNode, Prism::NilNode
        next
      else
        return false
      end
    end
    true
  end

  def solve(src,pairs,seeds)
    tree = Prism.parse(src)
    return unless tree.success? && pairs.map(&:first).uniq.size == pairs.size
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    calls = pairs.to_h { |k,a,b| [k,[a,b]] }
    known = seeds.dup
    output = {}
    fns = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless fns.map(&:name).uniq.size == fns.size
    round = 0
    loop do
      round += 1
      pending = {}
      fns.each do |fn|
        name = fn.name.to_s
        next if known.key?(name) || fn.parameters || !(Prism::StatementsNode === fn.body) || !fn.body.body.one?
        edges = []
        match = lambda do |node,decl|
          site = [node.location.start_offset,node.location.end_offset,node.name.to_s]
          rows = calls[site]
          next unless rows && rows.all? { |r| r["kind"]=="typed" && r["method_decls"]==[decl] } &&
            rows.first["return_type"] == rows.last["return_type"]
          edges << {site:,dispatch:AlignedExit.key(decl),observed:rows.first["return_type"]}
          rows.first["return_type"]
        end
        normal = lambda do |node|
          next unless Prism::CallNode === node && !node.receiver && !node.block && !node.safe_navigation?
          next unless plain_arguments?(node)
          target = node.name.to_s
          type = known[target] or next
          actual = match.call(node,"::#{owner}##{target}")
          next unless actual && (actual == "(#{type.delete_suffix('?')} | nil)" || (output.key?(target) && actual=="untyped" && !node.arguments))
          type
        end
        node = fn.body.body.first
        rule = "direct"
        if Prism::CallNode === node && node.name == :transaction
          next if node.receiver || node.arguments || !(Prism::BlockNode === node.block) || node.block.parameters
          next unless match.call(node,"::ActiveRecord::Transactions#transaction")
          body = node.block.body
          next unless Prism::StatementsNode === body && body.body.size == 2
          write,guard = body.body
          next unless Prism::LocalVariableWriteNode === write && normal.call(write.value)
          next unless Prism::UnlessNode === guard && !guard.else_clause && Prism::LocalVariableReadNode === guard.predicate &&
            guard.predicate.name == write.name && guard.statements&.body&.one?
          node = guard.statements.body.first
          rule = "transaction: normal guarded tail or nil on skip or Rollback"
        elsif Prism::IfNode === node
          next if node.subsequent || !node.statements&.body&.one? || !normal.call(node.predicate)
          node = node.statements.body.first
          rule = "guard: tail or nil on skip"
        end
        type = normal.call(node)
        next unless type&.match?(/\A::[A-Z]\w*\?\z/)
        pending[name] = {type:,rule:,round:,edges:}
      end
      break if pending.empty?
      output.merge!(pending)
      pending.each { |k,v| known[k] = v[:type] }
    end
    [owner,output]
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
  owner = sig[/^module ::([\w:]+) /,1] or raise
  seeds = {}
  data["evidence"].each do |e|
    next unless e["key"].take(2) == [owner,"instance"] && sig.lines.map(&:chomp).include?(e["after"])
    type = e["after"][/ -> (::[A-Z]\w*\?)\z/,1]
    seeds[e["key"].last] = type if type
  end
  mod,results = TransactionFlow.solve(src,rows.first["pairs"],seeds)
  raise unless mod == owner && results.any?
  results.each do |name,origin|
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"] == key }
    lines = sig.lines.map(&:chomp).select { _1.end_with?(" def #{name}: () ?{ (?) -> untyped } -> untyped") }
    raise unless lines.one?
    old = lines.first
    fresh = old.delete_suffix("untyped")+origin[:type]
    sig = sig.sub(old,fresh)
    data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:origin.merge(path:,
      assumes:"normal Rails transaction yields block result, rescues Rollback to nil; other exceptions escape. Revoke on dispatch, seed, host, body or library change. No nonlocal control through arguments.")}
    p [name,origin[:round],fresh]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
