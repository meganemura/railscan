# frozen_string_literal: true
require "json"
require "digest"
require "fileutils"
require "prism"
require "rbs"

# A synchronous loop can finish normally via the non-local return or by
# exhaustion. Reject the latter only with evidence for a nonempty, stable
# receiver and a raising final iteration on every rescued failure.
module NonemptyExit
  module_function

  def single(node)
    node.body.first if Prism::StatementsNode === node && node.body.one?
  end

  def raises?(node)
    c = single(node)
    Prism::CallNode === c && !c.receiver && !c.block && c.name==:raise
  end

  def resolve(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size==2 && !fn.parameters
    assign,branch = fn.body.body
    return unless Prism::LocalVariableWriteNode === assign && Prism::IfNode === branch
    from = assign.value
    return unless Prism::CallNode === from && !from.block && !from.safe_navigation? &&
      from.receiver&.slice=="Surfguard" && from.name==:resolve_public_ips
    return unless branch.predicate.slice=="#{assign.name}.empty?" && raises?(branch.statements) &&
      Prism::ElseNode === branch.subsequent && single(branch.subsequent.statements)&.slice==assign.name.to_s
    {source:fn.name,offset:from.location.start_offset,kind:"nonempty frozen Array[String] on normal exit"}
  end

  def rescued?(n)
    Prism::BeginNode === n && n.rescue_clause && !n.rescue_clause.subsequent && !n.ensure_clause && !n.else_clause
  end

  def loop_exit(fn,source)
    body = fn.body
    return unless rescued?(body) && raises?(body.rescue_clause.statements)
    wrap = single(body.statements)
    return unless Prism::CallNode === wrap && wrap.name==:timeout && wrap.receiver&.slice=="Timeout" &&
      !wrap.safe_navigation? && Prism::BlockNode === wrap.block && !wrap.block.parameters &&
      Prism::StatementsNode === wrap.block.body && wrap.block.body.body.size==2
    seed,loop_node = wrap.block.body.body
    return unless Prism::LocalVariableWriteNode === seed && seed.value.slice==source.to_s
    return unless Prism::CallNode === loop_node && loop_node.name==:each && !loop_node.arguments &&
      !loop_node.safe_navigation? && loop_node.receiver&.slice==seed.name.to_s && Prism::BlockNode === loop_node.block
    params = loop_node.block.parameters&.parameters
    return unless params && params.compact_child_nodes.one? && params.requireds.one? && Prism::RequiredParameterNode === params.requireds.first
    var = params.requireds.first.name
    inner = loop_node.block.body
    return unless rescued?(inner)
    jump = single(inner.statements)
    return unless Prism::ReturnNode === jump && jump.arguments&.arguments&.one?
    call = jump.arguments.arguments.first
    return unless Prism::CallNode === call && !call.receiver && !call.block &&
      call.arguments&.arguments&.one? && call.arguments.arguments.first.slice==var.to_s
    guard = single(inner.rescue_clause.statements)
    return unless Prism::IfNode === guard && !guard.subsequent && raises?(guard.statements) &&
      guard.predicate.slice=="#{var} == #{seed.name}.last"
    return if fn.breadth_first_search { |n| %i[break_node next_node redo_node retry_node yield_node].include?(n.type) ||
      (Prism::ReturnNode === n && !n.equal?(jump)) }
    {callee:call.name,site:call.location.start_offset,guard:guard.slice,iteration:loop_node.location.start_offset}
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,path,rel,api,out = ARGV
  data = JSON.parse(File.read(ledger))
  digest = Digest::SHA256.file(api).hexdigest
  raise "review contract" unless digest=="3a325c923742c0835e9de2572b73ebb91363a5fdfc9a3934f648f9a453894ca3"
  lock = File.read(File.join(app,"Gemfile.lock"))
  raise unless lock.lines.map(&:strip).include?("surfguard (0.2.0)")
  texts = data.fetch("sources").to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  tree = Prism.parse(texts.fetch(path))
  raise unless tree.success?
  classes = tree.value.statements.body.grep(Prism::ClassNode)
  raise unless classes.one?
  owner = classes.first.constant_path.slice
  defs = classes.first.body.body.grep(Prism::DefNode).reject(&:receiver)
  sources = defs.filter_map { NonemptyExit.resolve(_1) }
  raise unless sources.one?
  seed = sources.first
  exits = defs.filter_map { |f| r=NonemptyExit.loop_exit(f,seed[:source]); [f.name,r] if r }
  raise unless exits.one?
  method,edge = exits.first
  sig = File.read(File.join(root,rel))
  raise unless sig.lines[1].split.take(2)==["class","::#{owner}"]
  proof = {path:,api:digest,lock:Digest::SHA256.hexdigest(lock),seed:,edge:,
    assumes:"surfguard 0.2.0: frozen string array, synchronous timeout/each, stable iteration, standard last and reflexive string comparison, normal callee contract, no override, reflective entry or non-local exits from arguments. Withdraw on source, contract, guard or dispatch change."}
  [edge[:callee],seed[:source],method].each do |name|
    key = [owner,"instance",name.to_s]
    rows = sig.lines.map(&:chomp).select { _1.start_with?("  private def #{name}: ") }
    raise unless rows.one? && data["evidence"].none? { _1["key"]==key }
    before = rows.first
    if name==edge[:callee]
      raise unless texts.values.sum { _1.scan(/\b#{Regexp.escape(name.to_s)}\b/).size }==2 && before.end_with?(" -> ::String")
      after = before.sub("(untyped ","(::String ")
    else
      raise unless before.end_with?(" -> untyped")
      after = before.delete_suffix("untyped")+(name==method ? "::String" : "::Array[::String]")
    end
    raise unless after!=before
    if name==method && ENV["TRY_EXHAUSTION"]!="1"
      data["held_loop"] = {key:,before:,after:,proof:,reason:"each exhaustion modeled by checker; keep nonempty outcome as conditional evidence only"}
      next
    end
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,"origin"=>proof}
  end
  RBS::Parser.parse_signature(sig)
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
