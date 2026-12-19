# frozen_string_literal: true
require_relative "aligned_exit"

module HostLookup
  module_function
  def host(ns,mod)
    matches = ns.select { Array(_1["extends"]).include?(mod+"::ClassMethods") }
    entry = matches.first
    entry["name"] if matches.one? && entry["kind"]=="class" && Array(entry["includes"]).include?(mod)
  end

  def one(n)
    n.body.first if Prism::StatementsNode === n && n.body.one?
  end

  def infer(fn,mod,h,c)
    deps = {}
    read = lambda do |o,k,name|
      key = [o,k,name.to_s]
      deps[key.join("/")] = c[key]
      c.dig(key,:types)&.uniq
    end
    m = "::"+h
    n = one(fn.body)
    if Prism::AndNode === n
      a,b = n.left,n.right
      return unless Prism::CallNode === a && a.slice==a.name.to_s && read.call(mod,"instance",a.name)==["bool"]
      return unless Prism::CallNode === b && b.name==:future? && Prism::CallNode === b.receiver &&
        b.slice==b.receiver.name.to_s+".future?" &&
        read.call(h+"::_Record","instance",b.receiver.name)==["::ActiveSupport::TimeWithZone?"]
      return ["bool",deps,"TimeWithZone#future? bool on normal exit; nil raises"]
    end
    return unless Prism::IfNode === n && Prism::ElseNode === n.subsequent
    return if fn.breadth_first_search { %i[return_node block_node yield_node rescue_node].include?(_1.type) }
    init,use = n.statements.body
    return unless n.statements.body.size==2 && Prism::LocalVariableWriteNode === init &&
      Prism::CallNode === init.value && !init.value.receiver && init.value.name==:find_or_initialize_by &&
      read.call(h,"singleton",init.value.name)==["#{m} & #{m}::_Unsaved"]
    return unless Prism::IfNode === use && Prism::ElseNode === use.subsequent
    var = init.name.to_s
    return unless Prism::CallNode === use.predicate && use.predicate.slice=="#{var}.#{use.predicate.name}" &&
      one(use.statements)&.slice==var
    refresh = one(use.subsequent.statements)
    fallback = one(n.subsequent.statements)
    return unless Prism::CallNode === refresh && refresh.slice=="#{var}.#{refresh.name}" &&
      Prism::CallNode === fallback && !fallback.receiver && fallback.name!=:raise
    return unless read.call(mod,"instance",refresh.name)==["self | #{m} | nil"] &&
      read.call(h,"singleton",fallback.name)==["#{m} | nil"]
    [m+"?",deps,"normal find_or_initialize_by gives model; stable local; self substituted by host; nil retained"]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  ns = JSON.parse(File.read(boot)).fetch("namespaces")
  c = AlignedExit.contracts(root)
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/models/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==sha
    next unless src.include?("class_methods")
    tree = Prism.parse(src)
    top = HostLookup.one(tree.value.statements)
    next unless tree.success? && Prism::ModuleNode === top
    mod = top.constant_path.slice
    h = HostLookup.host(ns,mod) or next
    rel = path.sub(%r{\Aapp/models/(?:concerns/)?},"").delete_suffix(".rb")
    blocks = top.body.body.grep(Prism::CallNode).select { _1.name==:class_methods && !_1.receiver && Prism::BlockNode === _1.block }
    next unless blocks.one?
    [[top.body,rel,mod],[blocks.first.block.body,rel+"/class_methods",mod+"::ClassMethods"]].each do |body,file,o|
      next unless body && File.file?(File.join(root,file+".rbs"))
      original = File.read(File.join(root,file+".rbs"))
      next unless original.lines[1].split.take(2)==["module","::#{o}"]
      sig = original
      body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
        key = [o,"instance",fn.name.to_s]
        next unless c.dig(key,:types)==["untyped"]
        result = HostLookup.infer(fn,mod,h,c) or next
        next unless (o==mod)==(result.first=="bool")
        before = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/).first or next
        after = before.delete_suffix("untyped")+result.first
        puts after
        sig = sig.sub(before) { after }
        data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
          "origin"=>{path:,sha:,host:h,facts:Digest::SHA256.file(boot).hexdigest,deps:result[1],
            assumes:result.last+"; unique boot extender, ordinary dispatch, no overrides or other hosts. Revoke on source, dependency or host change."}}
      end
      next if original==sig
      RBS::Parser.parse_signature(sig)
      FileUtils.mkdir_p(File.dirname(File.join(out,file)))
      File.write(File.join(out,file+".rbs"),sig)
    end
  end
  File.write(out+".json",JSON.generate(data))
end
