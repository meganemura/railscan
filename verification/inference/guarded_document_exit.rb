# frozen_string_literal: true
require_relative "document_guard"

module GuardedDocumentExit
  module_function
  def field(node,local,calls)
    presence = Prism::CallNode === node && node.name==:presence && !node.arguments && !node.block && !node.safe_navigation?
    ref = presence ? node.receiver : node
    return unless Prism::CallNode === ref && !ref.block && !ref.safe_navigation? &&
      ref.name==:[] && Prism::LocalVariableReadNode === ref.receiver && ref.receiver.name==local &&
      ref.arguments&.arguments&.one? && Prism::StringNode === ref.arguments.arguments.first
    pos = [ref.location.start_offset,ref.location.end_offset,"[]"]
    x,y = calls[pos]
    return unless [x,y].all? { |r| r && r["kind"]=="typed" && r["method_decls"]==["::Hash#[]"] && r["return_type"]==x["return_type"] }
    if presence
      psite = [node.location.start_offset,node.location.end_offset,"presence"]
      return unless calls[psite]&.all? { |r| r["kind"]=="typed" && r["method_decls"]==["::Object#presence"] }
      return unless x["return_type"]=="(nil | ::String)" || x["return_type"]=="(::String | nil)"
      type = "::String?"
    else
      return unless x["return_type"]=="::document_value"
      type = "::document_value"
    end
    {pos:,type:,source:ref.arguments.arguments.first.unescaped,presence:}
  end

  def result(fn,write,calls)
    return unless fn.body.body[-2].equal?(write)
    branch = fn.body.body.last
    guards = []
    while Prism::IfNode === branch
      return unless NonemptyExit.raises?(branch.statements)
      guards << branch.predicate.slice
      branch = branch.subsequent
    end
    return unless Prism::ElseNode === branch
    hash = NonemptyExit.single(branch.statements)
    return unless Prism::HashNode === hash && hash.elements.any?
    fields = {}
    hash.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      label = pair.key.unescaped
      return if fields.key?(label) || !label.match?(/\A[a-z_]\w*\z/)
      edge = field(pair.value,write.name,calls) or return
      if edge[:presence]
        ref = "#{write.name}[#{edge[:source].dump}]"
        return unless guards.include?("!#{ref}.nil? && !#{ref}.is_a?(String)")
      end
      fields[label] = edge
    end
    [fields,guards]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,aligned,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  seed = data.fetch("held_loop")
  path = seed.dig("proof","path")
  src = File.read(File.join(app,path))
  rows = JSON.parse(File.read(aligned)).select { _1["path"]==path }
  raise unless rows.one? && rows.first["sha"]==Digest::SHA256.hexdigest(src) && data["sources"][path]==rows.first["sha"]
  pairs = rows.first.fetch("pairs")
  raise unless pairs.map(&:first).uniq.size==pairs.size
  calls = pairs.to_h { |k,a,b| [k,[a,b]] }
  klass = Prism.parse(src).value.statements.body.grep(Prism::ClassNode).first
  owner = klass.constant_path.slice
  entries = data["evidence"].select { |e| e["key"].first==owner && e["after"].end_with?(" -> "+DocumentGuard::DOC) }
  raise unless entries.one?
  parser = entries.first
  fn = klass.body.body.grep(Prism::DefNode).find { _1.name.to_s==parser.dig("origin","caller") } or raise
  write,_ = DocumentGuard.flow(fn,parser["key"].last,seed["key"].last)
  fields,guards = GuardedDocumentExit.result(fn,write,calls)
  raise unless fields
  type = "{ "+fields.map { |k,v| "#{k}: #{v[:type]}" }.join(", ")+" }"
  sig = File.read(File.join(root,rel))
  lines = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/)
  raise unless lines.one?
  before = lines.first
  after = before.delete_suffix("untyped")+type
  puts after
  key = [owner,"instance",fn.name.to_s]
  raise if data["evidence"].any? { _1["key"]==key }
  data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:{path:,parser:parser["key"],fields:,guards:,
    assumes:"standard presence, all rejecting paths raise, stable JSON hash values and identity, no mutation by predicates or alias. Revoke on any key, guard, dependency or dispatch change."}}
  sig = sig.sub(before) { after }
  RBS::Parser.parse_signature(sig)
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
