# frozen_string_literal: true
require_relative "factory_fallback"
require_relative "adapter_yield"
module SelfLiterals
  module_function
  def calls(tree,fn,path,owner,indexes)
    nodes = [tree]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    hits = nodes.grep(Prism::CallNode).select { _1.name==fn.name }
    return if hits.empty?
    hits.map do |n|
      return if n.receiver || n.block || !n.arguments&.arguments&.one?
      arg = n.arguments.arguments.first
      return unless Prism::SymbolNode === arg
      w = ShortExits.witness(n,path,indexes)
      return unless w && w[:call]["method_decls"]==["::#{owner}##{fn.name}"] && w[:call]["receiver_type"]=="self"
      [w,arg.unescaped]
    end
  end
end
if $PROGRAM_NAME==__FILE__
  app,root,input,boot,a,b,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  raise unless d["boot"]==Digest::SHA256.file(boot).hexdigest
  ns = JSON.parse(File.read(boot))["namespaces"]
  idx = [a,b].map { ShortExits.index(_1) }
  texts = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  texts.each do |path,s|
    next unless path.start_with?("app/") && path.end_with?(".rb") && s.include?("extend self")
    tree = Prism.parse(s).value
    tree.statements.body.grep(Prism::ModuleNode).each do |mod|
      owner = mod.constant_path.slice
      next if ns.any? { |x| x["name"]!=owner && %w[includes extends prepends].any? { |k| Array(x[k]).include?(owner) } }
      next unless mod.body.body.any? { _1.slice=="extend self" }
      file = AdapterYield.rel(owner)
      orig = sig = File.read(File.join(root,file))
      mod.body.body.grep(Prism::DefNode).each do |fn|
        next if fn.receiver || !fn.parameters&.requireds&.one? || fn.parameters.compact_child_nodes.size!=1
        key = [owner,"instance",fn.name.to_s]
        next if d["evidence"].any? { _1["key"]==key }
        arg = fn.parameters.requireds.first.name
        before = sig.lines.map(&:chomp).find { _1.start_with?("  private def #{fn.name}: (untyped #{arg})") } or next
        sites = SelfLiterals.calls(tree,fn,path,owner,idx) or next
        next if texts.any? { |p,t| p!=path && t.match?(/\b(?:send|public_send|method)\s*\(?\s*[:'"]#{fn.name}\b/) }
        after = before.sub("(untyped ","(::Symbol ")
        sig = sig.sub(before){ after }
        puts [owner,after].join(" ")
        d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
          "origin"=>{path:,sites:,assumes:"Stable extend self and sole definition unit, no external inclusion, reflective send or reopened private entries. Revoke on host, dispatch, source, caller or literal change."}}
      end
      next if sig==orig
      RBS::Parser.parse_signature(sig)
      FileUtils.mkdir_p(File.dirname(File.join(out,file)))
      File.write(File.join(out,file),sig)
    end
  end
  File.write(out+".json",JSON.generate(d))
end
