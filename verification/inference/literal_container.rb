# frozen_string_literal: true
require_relative "aligned_exit"

module LiteralContainer
  module_function
  def uniform(nodes)
    types = nodes.map { infer(_1) }.uniq
    types.first if types.one?
  end
  def infer(n)
    case n
    when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
    when Prism::IntegerNode then "::Integer"
    when Prism::FloatNode then "::Float"
    when Prism::SymbolNode then "::Symbol"
    when Prism::TrueNode, Prism::FalseNode then "bool"
    when Prism::ArrayNode
      t = uniform(n.elements) or return
      "::Array[#{t}]"
    when Prism::HashNode
      return unless n.elements.all? { Prism::AssocNode === _1 }
      k = uniform(n.elements.map(&:key)) or return
      v = uniform(n.elements.map(&:value)) or return
      "::Hash[#{k}, #{v}]"
    end
  end

  def result(fn)
    return unless Prism::StatementsNode === fn.body
    return if fn.breadth_first_search { %i[return_node begin_node block_node yield_node].include?(_1.type) }
    n = fn.body.body.last
    infer(n) if Prism::ArrayNode === n || Prism::HashNode === n
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  c = AlignedExit.contracts(root)
  data["sources"].each do |path,sha|
    next unless path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==sha
    tree = Prism.parse(src)
    next unless tree.success?
    scopes = tree.value.statements.body.select { Prism::ClassNode === _1 || Prism::ModuleNode === _1 }
    next unless scopes.one?
    top = scopes.first
    next unless Prism::StatementsNode === top.body
    owner = top.constant_path.slice
    rel = path.sub(%r{\A(?:test/test_helpers|app/\w+|lib)/(?:concerns/)?},"").delete_suffix(".rb")+".rbs"
    next unless File.file?(File.join(root,rel))
    sig = original = File.read(File.join(root,rel))
    next unless sig.lines[1].split[1]=="::"+owner
    defs = top.body.body.grep(Prism::DefNode).reject(&:receiver)
    defs.each do |fn|
      t = LiteralContainer.result(fn) or next
      key = [owner,"instance",fn.name.to_s]
      next unless c.dig(key,:types)==["untyped"] && defs.count { _1.name==fn.name }==1
      before = sig.lines.take_while { _1.chomp!="end" }.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/).first or next
      prior = data["evidence"].select { _1["key"]==key }
      next unless prior.empty? || (prior.one? && before.end_with?(prior.first.fetch("after")))
      after = before.delete_suffix("untyped")+t
      puts [owner,fn.name,t].inspect
      sig = sig.sub(before) { after }
      data["evidence"].delete(prior.first) unless prior.empty?
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,sha:,prior:,offset:fn.body.body.last.location.start_offset,
          assumes:"Ruby fresh literal and normal interpolation exit. No post-return mutation through aliases or alternate definition. Withdraw on source, dispatch or escape changes."}}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
