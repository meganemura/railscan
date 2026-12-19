# frozen_string_literal: true
require_relative "aligned_exit"

module MemoRelation
  module_function
  def infer(fn,c)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size==2
    guard,read = fn.body.body
    return unless Prism::UnlessNode === guard && !guard.else_clause && Prism::InstanceVariableReadNode === read &&
      guard.predicate.slice=="defined?(#{read.name})" && guard.statements.body.one?
    w = guard.statements.body.first
    return unless Prism::InstanceVariableWriteNode === w && w.name==read.name
    n = w.value
    return unless Prism::CallNode === n && !n.safe_navigation? && !n.block
    scope = n.receiver
    return unless Prism::CallNode === scope && scope.receiver && !scope.safe_navigation? && !scope.block
    owner = scope.receiver.slice
    return unless /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(owner)
    r = owner+"::ActiveRecord_Relation"
    deps = [[owner,"singleton",scope.name.to_s],[r,"instance",n.name.to_s],[owner,"singleton",n.name.to_s]].map { |k| c[k] }
    t = "::#{owner} | nil"
    return unless deps.all? && deps.map { _1[:types].uniq }==[["::"+r],[t],[t]]
    [read.name.to_s,t,deps]
  end

  def join(fn,types)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    n = fn.body.body.first
    return unless Prism::IfNode === n && Prism::ElseNode === n.subsequent && Prism::LocalVariableWriteNode === n.predicate
    a = n.predicate
    b = n.subsequent.statements.body
    return unless b.one? && n.statements.body.one?
    test = n.statements.body.first
    return unless Prism::IfNode === test && !test.subsequent && test.statements.body.one? &&
      Prism::LocalVariableReadNode === test.statements.body.first && test.statements.body.first.name==a.name &&
      Prism::CallNode === test.predicate && test.predicate.slice=="#{a.name}.#{test.predicate.name}"
    arms = [a.value,b.first].map do |x|
      return unless Prism::CallNode === x && x.slice==x.name.to_s
      t = types[x.name.to_s]
      return unless t && /\A::[A-Z]\w*(?:::[A-Z]\w*)* \| nil\z/.match?(t)
      t.delete_suffix(" | nil")
    end
    (arms.uniq+["nil"]).join(" | ")
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,path,file,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  src = File.read(File.join(app,path))
  sha = Digest::SHA256.hexdigest(src)
  raise unless sha==data["sources"][path]
  tree = Prism.parse(src)
  raise unless tree.success?
  top = tree.value.statements.body.first
  owner = top.constant_path.slice
  c = AlignedExit.contracts(root)
  sig = File.read(File.join(root,file+".rbs"))
  raise unless sig.lines[1].split[1]=="::"+owner
  defs = top.body.body.grep(Prism::DefNode).reject(&:receiver)
  types = {}
  proofs = {}
  defs.each do |fn|
    k = fn.name.to_s
    t = c.dig([owner,"instance",k],:types)
    types[k] = t.first if t&.one? && t.first!="untyped"
    tuple = MemoRelation.infer(fn,c) or next
    var,result,deps = tuple
    uses = Dir.glob("{app,lib,config,test,db}/**/*.rb",base:app).select { File.read(File.join(app,_1)).include?(var) }
    next unless uses==[path] && src.scan(/#{Regexp.escape(var)}\b/).size==3
    types[k] = result
    proofs[k] = {var:,deps:,uses:,source:fn.location.start_offset}
    sig = sig.lines.insert(2,"  #{var}: (#{result})\n").join
  end
  defs.each do |fn|
    t = MemoRelation.join(fn,types) or next
    proofs[fn.name.to_s] = {source:fn.location.start_offset,inputs:types.dup,ivars:proofs.dup}
    types[fn.name.to_s] = t
  end
  proofs.each do |name,proof|
    if proof[:var] && ENV["PROJECT_MEMO"]!="1"
      (data["held_memos"] ||= []) << {owner:,name:,path:,sha:,proof:,type:types[name],reason:"nullable reread requires correlation with state guard; diagnostics retained in full trial"}
      next
    end
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"]==key }
    before = sig.lines.map(&:chomp).grep(/^  def #{name}: .* -> untyped$/).fetch(0)
    after = before.delete_suffix("untyped")+"("+types[name]+")"
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{path:,sha:,proof:,assumes:"Standard relation delegation, unique memo write, no other hosts overriding calls or reflective writes. Unset or cached nil retained. Revoke on source set, scope, interface, model or dispatch changes."}}
  end
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
