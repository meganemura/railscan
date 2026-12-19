# frozen_string_literal: true
require_relative "aligned_exit"

# Conditional impact replay only. Never edit the original boot.
module RollbackProbe
  module_function
  def direct(tree, sites)
    top = tree.statements.body
    return {} unless top.one?
    mod = top.first
    return {} unless Prism::ClassNode === mod || Prism::ModuleNode === mod
    out = {}
    mod.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver || fn.parameters
      next unless Prism::StatementsNode === fn.body && fn.body.body.one?
      call = fn.body.body.first
      next unless Prism::CallNode === call && !call.receiver && !call.block && call.name == :update!
      queue = [call]
      queue.each { queue.concat(_1.compact_child_nodes) }
      next if queue.any? { !%i[call_node keyword_hash_node arguments_node assoc_node symbol_node nil_node constant_read_node].include?(_1.type) }
      site = [call.location.start_offset,call.location.end_offset,"update!"]
      next unless sites.key?(site)
      key = [mod.constant_path.slice.delete_prefix("::"),"instance",fn.name.to_s]
      raise "redefinition" if out.key?(key)
      out[key] = sites.fetch(site)
    end
    out
  end
end

if $PROGRAM_NAME == __FILE__
  app,root,ledger,pairs,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  deps = {}
  leaves = {}
  count = 0
  JSON.parse(File.read(pairs)).each do |row|
    count += row["pairs"].count { _1.first.last == "update!" }
    calls = AlignedExit.index(row["pairs"]).select { |k,(decl,t)| k.last=="update!" && decl.end_with?("#update!") && t=="true" }
    next if calls.empty?
    src = File.read(File.join(app,row["path"]))
    raise unless Digest::SHA256.hexdigest(src)==row["sha"]
    tree = Prism.parse(src)
    raise unless tree.success?
    sites = calls.to_h do |site,(decl,_)|
      key = AlignedExit.key(decl)
      proof = row.slice("path","sha").merge(site:,key:)
      (deps[key] ||= []) << proof
      [site,proof]
    end
    leaves.merge!(RollbackProbe.direct(tree.value,sites)) { raise "ambiguous" }
  end
  proof = {axiom:"Rails 439aad5a update! status true or nil on swallowed Rollback",
    revoke:"boot, lookup, override, source, declaration, checker alignment or transaction semantics change",
    paired_sites:count, resolved:deps.values.sum(&:size), generated:[]}
  pending = deps.keys + leaves.keys
  Dir["#{root}/**/*.rbs"].sort.each do |file|
    src = File.read(file)
    next unless pending.any? { src.include?("def #{_1.last}:") }
    lines = src.lines
    RBS::Parser.parse_signature(src).last.each do |d|
      next unless d.respond_to?(:members)
      d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key = [d.name.to_s.delete_prefix("::"),m.kind.to_s,m.name.to_s]
        next unless deps.key?(key) || leaves.key?(key)
        raise "duplicate" unless pending.delete(key)
        raise if m.overloading? || m.overloads.empty? || !m.overloads.all? { _1.method_type.type.return_type.to_s=="true" }
        if deps.key?(key)
          raise unless (d.respond_to?(:super_class) && d.super_class&.name.to_s=="::ApplicationRecord") ||
            (RBS::AST::Declarations::Interface === d && key.first.end_with?("::_Record"))
          raise unless m.overloads.size==3
        end
        range = (m.location.start_line-1)..(m.location.end_line-1)
        before = lines[range].join.chomp
        after = before.gsub(/ -> true$/, " -> (true | nil)")
        raise unless after.scan(/ -> \(true \| nil\)$/).size == m.overloads.size && after.lines.size==m.overloads.size
        lines[range] = (after+"\n").lines
        entry = {boot:data.fetch("boot"),key:,before:,after:,deps:deps[key] || [leaves.fetch(key)],origin:"rollback_probe"}
        (deps[key] ? proof[:generated] : data.fetch("evidence")) << entry
      end
    end
    next if lines.join == src
    RBS::Parser.parse_signature(lines.join)
    target = File.join(out,file.delete_prefix(root+"/"))
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target,lines.join)
  end
  raise pending.inspect unless pending.empty?
  p [count,proof[:resolved],deps.size,leaves.keys]
  File.write(out+".json",JSON.pretty_generate(data.merge(rollback:proof)))
end
