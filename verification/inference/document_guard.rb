# frozen_string_literal: true
require_relative "nonempty_exit"

module DocumentGuard
  module_function
  DOC = "::Hash[::String, ::document_value]"
  def parser(fn)
    return unless NonemptyExit.rescued?(fn.body) && NonemptyExit.raises?(fn.body.rescue_clause.statements)
    return unless fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes.one?
    param = fn.parameters.requireds.first.name
    write,guard,*tail = fn.body.statements.body
    return unless tail.empty? && Prism::LocalVariableWriteNode === write && write.value.slice=="JSON.parse(#{param})"
    return unless Prism::IfNode === guard && guard.predicate.slice=="#{write.name}.is_a?(Hash)" &&
      NonemptyExit.single(guard.statements)&.slice==write.name.to_s && Prism::ElseNode === guard.subsequent &&
      NonemptyExit.raises?(guard.subsequent.statements)
    param
  end

  def flow(fn,parser,producer)
    return unless Prism::StatementsNode === fn.body
    seed = fn.body.body.find { |s| Prism::LocalVariableWriteNode === s && s.value.slice=="#{parser}(#{producer})" }
    return unless seed && fn.body.body.last.location.start_offset > seed.location.end_offset
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| n!=seed && n.respond_to?(:name) && n.name==seed.name &&
      n.type.to_s.start_with?("local_variable") && !n.is_a?(Prism::LocalVariableReadNode) }
    targets = nodes.grep(Prism::CallNode).select do |c|
      c.location.start_offset>seed.location.end_offset && !c.receiver && !c.block &&
        c.arguments&.arguments&.one? && c.arguments.arguments.first.slice==seed.name.to_s
    end
    [seed,targets]
  end

  def array_predicate(fn,input)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size==2
    read,check = fn.body.body
    return unless Prism::LocalVariableWriteNode === read && read.value.slice.match?(/\A#{input}\["\w+"\]\z/)
    v = read.name
    check.slice.match?(/\A#{v}\.nil\? \|\| \(#{v}\.is_a\?\(Array\) && #{v}\.all\?\(String\) && #{v}\.include\?\("\w+"\)\)\z/)
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  seed = data.fetch("held_loop")
  owner,kind,producer = seed.fetch("key")
  raise unless kind=="instance" && seed["after"].end_with?(" -> ::String")
  path = seed.dig("proof","path")
  texts = data["sources"].to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  ast = Prism.parse(texts.fetch(path))
  raise unless ast.success?
  klass = ast.value.statements.body.grep(Prism::ClassNode).find { _1.constant_path.slice==owner } or raise
  fns = klass.body.body.grep(Prism::DefNode).reject(&:receiver)
  parsers = fns.select { DocumentGuard.parser(_1) }
  raise unless parsers.one?
  parser = parsers.first
  flows = fns.filter_map { |f| link = DocumentGuard.flow(f,parser.name,producer); [f,*link] if link }
  raise unless flows.one?
  caller_fn,write,targets = flows.first
  sig = File.read(File.join(root,rel))
  doc = File.read(File.join(root,"document_value.rbs"))
  raise unless doc.lines.map(&:strip).include?("type document_value = ::String | ::Integer | ::Float | bool | nil | ::Array[::document_value] | ::Hash[::String, ::document_value]")
  candidates = [parser.name,*targets.map(&:name)]
  raise unless candidates.uniq==candidates
  other = {}
  JSON.parse(File.read(ARGV.fetch(5))).each do |r|
    next unless r["path"]!=path && data["sources"][r["path"]]==r["sha"]
    r["pairs"].each do |span,a,b|
      decl = a["method_decls"]
      next unless decl&.one? && decl==b["method_decls"] && a["kind"]=="typed" && b["kind"]=="typed"
      next if decl.first.start_with?("::#{owner}#")
      other[[r["path"],*span]] = decl.first
    end
  end
  excluded = []
  seen = Hash.new { |h,k| h[k]=[] }
  texts.each do |file,src|
    next unless candidates.any? { src.include?(_1.to_s) }
    if !file.end_with?(".rb")
      raise file if candidates.any? { src.match?(/(?<![.\w])#{Regexp.escape(_1.to_s)}\s*\(/) }
      next
    end
    t = Prism.parse(src)
    raise unless t.success?
    t.value.breadth_first_search do |node|
      if Prism::CallNode === node && !node.receiver && candidates.include?(node.name)
        k = [file,node.location.start_offset,node.location.end_offset,node.name.to_s]
        if other.key?(k)
          excluded << [k,other.fetch(k)]
        else
          seen[node.name] << [file,node.location.start_offset]
        end
      elsif Prism::SymbolNode === node && candidates.include?(node.unescaped.to_sym)
        seen[node.unescaped.to_sym] << [file,"symbol"]
      end
      false
    end
  end
  proof = {path:,excluded:,caller:caller_fn.name,producer:seed["key"],guard:parser.name,local:write.name,
    document:Digest::SHA256.hexdigest(doc),assumes:"standard JSON defaults, no object additions or non-standard converters; root Hash guard, ordinary lookup and closed private entry without alias mutation. Revoke on producer, options, source or dispatch change."}
  candidates.each do |name|
    key = [owner,"instance",name.to_s]
    site = name==parser.name ? write.value : targets.find { _1.name==name }
    raise [name,seen[name]].inspect unless seen[name]==[[path,site.location.start_offset]]
    fn = fns.find { _1.name==name } or raise
    raise unless fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes.one?
    arg = fn.parameters.requireds.first.name
    raise if data["evidence"].any? { _1["key"]==key }
    old = sig.lines.map(&:chomp).select { _1.start_with?("  private def #{name}: (untyped #{arg})") }
    raise unless old.one?
    before = old.first
    input = name==parser.name ? "::String" : DocumentGuard::DOC
    after = before.sub("(untyped ","(#{input} ")
    if name==parser.name
      raise unless after.end_with?(" -> ::Hash[untyped, untyped]")
      after = after.delete_suffix("::Hash[untyped, untyped]")+DocumentGuard::DOC
    elsif DocumentGuard.array_predicate(fn,arg) && after.end_with?(" -> untyped")
      after = after.delete_suffix("untyped")+"bool"
    end
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,"origin"=>proof.merge(site:seen[name])}
  end
  RBS::Parser.parse_signature(sig)
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
