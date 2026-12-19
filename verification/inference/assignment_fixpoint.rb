# frozen_string_literal: true
require_relative "aligned_exit"

module AssignmentFixpoint
  module_function
  def expr(n,known,used)
    case n
    when Prism::StatementsNode
      expr(n.body.last,known,used)
    when Prism::ParenthesesNode
      expr(n.body,known,used)
    when Prism::ElseNode
      expr(n.statements,known,used)
    when Prism::IfNode
      a = expr(n.statements,known,used) or return
      b = n.subsequent ? expr(n.subsequent,known,used) : ["nil"]
      a|b if b
    when Prism::OrNode, Prism::AndNode
      a = expr(n.left,known,used) or return
      values = a.flat_map { |t| t=="bool" ? ["true","false"] : [t] }
      falsey,truthy = values.partition { |t| ["nil","false"].include?(t) }
      keep,pass = Prism::OrNode === n ? [truthy,falsey] : [falsey,truthy]
      if pass.empty?
        keep.uniq
      else
        b = expr(n.right,known,used) or return
        union = keep | b
        if union.include?("bool") || (union.include?("true") && union.include?("false"))
          union = (union-%w[true false]) | ["bool"]
        end
        union
      end
    when Prism::CallNode
      return if n.block || n.safe_navigation?
      if n.receiver.nil? && known[n.name]
        used << n.name
        return known[n.name]
      end
      return ["bool"] if %w[request.get? request.head?].include?(n.slice)
      return ["::String","nil"] if n.receiver&.slice=="cookies" && [:delete,:[]].include?(n.name) &&
        n.arguments&.arguments&.one? && [Prism::SymbolNode,Prism::StringNode,Prism::InterpolatedStringNode].include?(n.arguments.arguments.first.class)
      return unless n.attribute_write? && n.name==:[]= && n.receiver.slice=="cookies.signed.permanent"
      h = n.arguments.arguments.last
      return unless Prism::HashNode === h && h.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
      keys = h.elements.map { _1.key.unescaped }
      return unless keys.sort==%w[httponly same_site value]
      fields = h.elements.to_h { [_1.key.unescaped,_1.value] }
      return unless Prism::TrueNode === fields["httponly"] && fields["same_site"].slice==":lax"
      ["{ value: ::String, httponly: true, same_site: :lax }"]
    end
  end

  def solve(defs,known)
    proofs = {}
    round = 0
    loop do
      round += 1
      old = known.size
      defs.each do |fn|
        next if known.key?(fn.name) || !fn.body
        next if fn.body.breadth_first_search { %i[return_node begin_node yield_node block_node].include?(_1.type) }
        deps = []
        t = expr(fn.body,known,deps) or next
        next if t.empty?
        proofs[fn.name] = {offset:fn.location.start_offset,inputs:deps.uniq.to_h { [_1,known.fetch(_1)] },round:round}
        known[fn.name] = t
      end
      break if known.size==old
    end
    proofs
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,api,path,file,out = ARGV
  raise if File.exist?(out)
  digest = Digest::SHA256.file(api).hexdigest
  raise unless digest=="df80220b37997fde49a3c2a6a7f54df3cbabd469ef5f3b960a2898c7b627086a"
  data = JSON.parse(File.read(ledger))
  src = File.read(File.join(app,path))
  sha = Digest::SHA256.hexdigest(src)
  raise unless data["sources"][path]==sha
  tree = Prism.parse(src)
  raise unless tree.success?
  top = tree.value.statements.body.first
  owner = top.constant_path.slice
  defs = top.body.body.grep(Prism::DefNode).reject(&:receiver)
  raise unless defs.map(&:name).uniq.size==defs.size
  sig = File.read(File.join(root,file+".rbs"))
  known = {}
  deps = {}
  AlignedExit.contracts(root).each do |k,v|
    next unless k.take(2)==[owner,"instance"] && v[:types].one?
    t = v[:types].first.split(" | ")
    next unless t.all? { /\A(?:nil|true|false|bool|::[A-Z]\w*(?:::[A-Z]\w*)*)\z/.match?(_1) }
    known[k.last.to_sym] = t
    deps[k.last] = v
  end
  proofs = AssignmentFixpoint.solve(defs,known)
  proofs.each do |name,proof|
    key = [owner,"instance",name.to_s]
    before = sig.lines.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(name.to_s)}: .* -> untyped$/).first or next
    prior = data["evidence"].select { _1["key"]==key }
    raise unless prior.empty? || (prior.one? && before.end_with?(prior.first.fetch("after")))
    data["evidence"].delete(prior.first) unless prior.empty?
    types = known.fetch(name)
    after = before.delete_suffix("untyped")+(types.one? ? types.first : "("+types.join(" | ")+")")
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{prior:,path:,sha:,digest:,proof:,proofs:,deps:,
        assumes:"Rails standard signed permanent jar serializes value to String, retains literal flags and may add fields. Raw jar contains only string values, absent delete returns nil. Request predicates boolean. Closed dispatch and no custom middleware or mutation. Revoke on API, writer set, source, exit or dispatch change."}}
  end
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
