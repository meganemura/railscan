# frozen_string_literal: true
require_relative "aligned_exit"

module PrivateBinding
  module_function
  def edge(fn,calls,contracts)
    return if fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body)
    write,branch = fn.body.body
    return unless Prism::LocalVariableWriteNode === write && Prism::IfNode === branch
    sink = branch.predicate
    return unless Prism::CallNode === sink && !sink.receiver && !sink.block && sink.arguments&.arguments&.one?
    arg = sink.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.depth.zero? && arg.name==write.name
    src = write.value
    return unless Prism::CallNode === src && !src.safe_navigation? && !src.block
    return if src.breadth_first_search { |n| %i[block_node lambda_node yield_node return_node].include?(n.type) }
    a = AlignedExit.lookup(src,calls)
    b = AlignedExit.lookup(sink,calls)
    return unless a && b
    factory = AlignedExit.key(a.first)
    return unless factory[1]=="singleton" && factory.last==src.name.to_s && a.last=="::"+factory.first
    decl = contracts[factory]
    return unless decl && decl[:types]==[a.last] && decl[:sources].one?
    {key:AlignedExit.key(b.first),factory:,signature:decl[:sources].first,type:a.last,
     offsets:[src.location.start_offset,write.location.start_offset,sink.location.start_offset]}
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  contracts = AlignedExit.contracts(root)
  texts = data.fetch("sources").to_h do |path,sha|
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src)==sha
    [path,src]
  end
  patches = {}
  JSON.parse(File.read(aligned)).each do |row|
    path = row.fetch("path")
    next unless path.start_with?("app/models/") && path.end_with?(".rb") && texts.key?(path)
    next unless row["sha"]==data["sources"][path] && row["pairs"].map(&:first).uniq.size==row["pairs"].size
    tree = Prism.parse(texts.fetch(path))
    next unless tree.success? && tree.value.statements.body.one?
    mod = tree.value.statements.body.first
    next unless (Prism::ModuleNode === mod || Prism::ClassNode === mod) && Prism::StatementsNode === mod.body
    calls = AlignedExit.index(row["pairs"])
    fns = mod.body.body.grep(Prism::DefNode)
    fns.each do |fn|
      edge = PrivateBinding.edge(fn,calls,contracts) or next
      owner,kind,name = key = edge.fetch(:key)
      next unless owner==mod.constant_path.slice && kind=="instance" && name==fn.body.body[1].predicate.name.to_s
      targets = fns.select { _1.name.to_s==name && !_1.receiver }
      next unless targets.one?
      params = targets.first.parameters
      next unless params && params.compact_child_nodes.one? && params.requireds.one?
      next unless Prism::RequiredParameterNode === params.requireds.first
      formal = params.requireds.first.name
      # Refuse every additional textual occurrence, including symbol references.
      next unless texts.values.sum { _1.scan(Regexp.new(Regexp.escape(name))).size }==2
      next if data["evidence"].any? { _1["key"]==key }
      rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
      sig = patches[rel] || File.read(File.join(root,rel))
      next unless sig.lines[1].match?(/^(class|module) ::#{Regexp.escape(owner)}(?: |$)/)
      lines = sig.lines.take_while { _1.chomp!="end" }.map(&:chomp).select { _1.start_with?("  private def #{name}: (untyped #{formal})") }
      next unless lines.one? && contracts.fetch(key)[:sources].one?
      old = lines.first
      fresh = old.sub("(untyped ","(#{edge[:type]} ")
      patches[rel] = sig.sub(old) { fresh }
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>fresh,
        "origin"=>{path:,source:row["sha"],edge:,caller:fn.name,closed_sources:Digest::SHA256.hexdigest(JSON.generate(data["sources"])),
          assumes:"ordinary factory contract on normal return, exact dispatch; closed private entry without reflection, external sends, host override or binding mutation. Revoke on any source, signature or lookup change."}}
      p [key,fresh]
    end
  end
  raise if patches.empty? || File.exist?(out)
  patches.each do |rel,sig|
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
