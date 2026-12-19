# frozen_string_literal: true
require_relative "aligned_exit"

module RescueJoin
  module_function
  def exits(node,calls)
    case node
    when Prism::StatementsNode
      exits(node.body.last,calls)
    when Prism::IfNode, Prism::UnlessNode
      other = Prism::UnlessNode === node ? node.else_clause : node.subsequent
      left = exits(node.statements,calls) or return
      right = other ? exits(other,calls) : [["nil","implicit else"]]
      left+right if right
    when Prism::ElseNode
      exits(node.statements,calls)
    when Prism::NilNode then [["nil",node.location.start_offset]]
    when Prism::SelfNode then [["self",node.location.start_offset]]
    when Prism::CallNode
      return [] if !node.receiver && node.name==:raise && !node.block
      answer = AlignedExit.lookup(node,calls) or return
      decl,t = answer
      return unless /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(t) && decl=="#{t}.find_by!" && node.name==:find_by!
      [[t,[decl,node.location.start_offset]]]
    end
  end

  def infer(fn,calls)
    n = fn.body
    return unless Prism::BeginNode === n && n.rescue_clause && !n.ensure_clause && !n.else_clause
    return if fn.breadth_first_search { |x| %i[return_node retry_node next_node break_node yield_node redo_node rescue_modifier_node block_node].include?(x.type) ||
      (Prism::BeginNode === x && !x.equal?(n)) }
    normal = exits(n.statements,calls) or return
    branches = [{via:"normal",values:normal}]
    r = n.rescue_clause
    while r
      outcomes = exits(r.statements,calls) or return
      branches << {via:r.exceptions.map(&:slice),values:outcomes}
      r = r.subsequent
    end
    types = branches.flat_map { _1[:values].map(&:first) }.uniq
    return if types.empty?
    types = (types-["nil"])+["nil"] if types.include?("nil")
    [types.one? ? types.first : "("+types.join(" | ")+")",branches]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise if File.exist?(out)
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.start_with?("app/models/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise unless data["sources"][path]==row["sha"] && row["sha"]==Digest::SHA256.hexdigest(src)
    next unless src.include?("rescue")
    tree = Prism.parse(src)
    next unless tree.success?
    owners = tree.value.statements.body.select { |n| Prism::ClassNode === n || Prism::ModuleNode === n }
    next unless owners.one? && Prism::StatementsNode === owners.first.body
    owner = owners.first.constant_path.slice
    rel = path.sub(%r{\Aapp/models/(?:concerns/)?},"").sub(/\.rb$/,".rbs")
    next unless File.file?(File.join(root,rel))
    original = File.read(File.join(root,rel))
    next unless original.lines[1].split[1]=="::"+owner
    sig = original
    calls = AlignedExit.index(row["pairs"])
    defs = owners.first.body.body.grep(Prism::DefNode).reject(&:receiver)
    defs.each do |fn|
      next unless defs.count { _1.name==fn.name }==1
      key = [owner,"instance",fn.name.to_s]
      next if data["evidence"].any? { _1["key"]==key }
      result = RescueJoin.infer(fn,calls) or next
      lines = sig.lines.take_while { _1.chomp!="end" }.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/)
      next unless lines.one?
      before = lines.first
      after = before.delete_suffix("untyped")+result.first
      puts after
      sig = sig.sub(before) { after }
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,source:row["sha"],branches:result.last,
          assumes:"standard find_by! dispatch with single model result or exception; standard raise, no nonlocal exits or redefinition. Revoke on body, lookup, overload or exception change."}}
    end
    next if original==sig
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
