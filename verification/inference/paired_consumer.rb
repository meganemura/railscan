# frozen_string_literal: true
require_relative "aligned_exit"

module PairedConsumer
  module_function
  def derive(src,selector,pairs)
    tree = Prism.parse(src)
    return unless tree.success?
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    q = [tree.value]
    q.each { q.concat(_1.compact_child_nodes) }
    defs = q.grep(Prism::DefNode).select { _1.name.to_s == selector }
    return unless defs.one? && mod.body.body.include?(defs.first)
    fn = defs.first
    param = fn.parameters&.requireds&.first
    return unless !fn.receiver && Prism::RequiredParameterNode === param && fn.parameters.compact_child_nodes == [param]
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    x = param.name.to_s
    guard = fn.body.body.first
    return unless Prism::IfNode === guard && guard.predicate.slice == "#{x}.html_safe?" &&
      guard.statements&.slice == x && Prism::ElseNode === guard.subsequent &&
      guard.subsequent.statements&.slice == "Rails::Html::FullSanitizer.new.sanitize(#{x})"
    return if q.grep(Prism::SymbolNode).any? { _1.unescaped == selector }
    return unless pairs.map(&:first).uniq.size == pairs.size
    index = AlignedExit.index(pairs)
    rows = []
    q.grep(Prism::CallNode).each do |call|
      next unless call.name.to_s == selector
      return if call.receiver || call.block || call.arguments&.arguments&.size != 1
      arg = call.arguments.arguments.first
      return unless Prism::CallNode === arg && !arg.receiver && !arg.arguments
      site = [call.location.start_offset,call.location.end_offset,selector]
      _,a,b = pairs.find { _1.first == site }
      return unless [a,b].all? { |v| v && v["kind"] == "typed" && v["method_decls"] == ["::#{owner}##{selector}"] }
      decl,type = AlignedExit.lookup(arg,index)
      return unless ["::String","(::String | nil)"].include?(type)
      rows << {site:,dispatch:AlignedExit.key(decl),type:,span:[arg.location.start_offset,arg.location.end_offset]}
    end
    return if rows.empty?
    [owner,x,rows]
  end
end

if $PROGRAM_NAME == __FILE__
  app,dir,ledger,aligned,path,selector,rel,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src) == sha
    raise file if file != path && src.lines.any? { !_1.lstrip.start_with?("#") && _1.include?(selector) }
    [file,src]
  end
  rows = JSON.parse(File.read(aligned)).select { _1["path"] == path }
  raise unless rows.one? && rows.first["sha"] == data["sources"].fetch(path)
  owner,x,edges = PairedConsumer.derive(texts.fetch(path),selector,rows.first.fetch("pairs"))
  raise "open" unless edges
  contracts = AlignedExit.contracts(dir)
  edges.each do |e|
    c = contracts.fetch(e[:dispatch])
    raise unless c[:types].uniq == [e[:type] == "::String" ? "::String" : "::String?"]
    e[:contract] = c
  end
  key = [owner,"instance",selector]
  raise if data["evidence"].any? { _1["key"] == key }
  sig = File.read(File.join(dir,rel))
  old = "  private def #{selector}: (untyped #{x}) ?{ (?) -> untyped } -> untyped"
  raise unless sig.include?("module ::#{owner} ") && sig.lines.map(&:chomp).count(old) == 1
  input = edges.any? { _1[:type].include?("nil") } ? "::String?" : "::String"
  fresh = old.sub("(untyped ","(#{input} ").delete_suffix("untyped")+"::String?"
  data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,edges:,
    axiom:"FullSanitizer#sanitize maps nullable string to nullable string on normal completion; identity arm preserves input.",
    assumes:"closed private calls, no reflective or external edges, ordinary Rails lookup. Withdraw on new source, contract, dispatch or library change."}}
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig.sub(old,fresh))
  File.write(out+".json",JSON.generate(data))
  p [fresh,edges.size]
end
