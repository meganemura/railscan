# frozen_string_literal: true
require_relative "aligned_exit"

module PolyExit
  module_function
  def literal(node)
    node.unescaped if Prism::SymbolNode === node
  end

  def option(node,key)
    return unless Prism::KeywordHashNode === node
    rows = node.elements.select { Prism::AssocNode === _1 && literal(_1.key) == key }
    rows.first.value if rows.one?
  end

  def targets(owner,base)
    calls = owner.body.body.grep(Prism::CallNode)
    d,t = [:delegate,:delegated_type].map do |selector|
      rows = calls.select { _1.name == selector }
      return unless rows.one? && !rows.first.receiver && !rows.first.block && rows.first.arguments&.arguments&.size == 2
      rows.first.arguments.arguments
    end
    return unless literal(d.first) && literal(t.first) && literal(option(d.last,"to")) == literal(t.first) && d.last.elements.one?
    return unless t.last.elements.all? { Prism::AssocNode === _1 && %w[types dependent].include?(literal(_1.key)) }
    const = option(t.last,"types")
    return unless Prism::ConstantPathNode === const && const.parent.slice == base.constant_path.slice
    writes = base.body.body.grep(Prism::ConstantWriteNode).select { _1.name == const.name }
    return unless writes.one? && Prism::ArrayNode === writes.first.value
    nodes = writes.first.value.elements
    return unless nodes.any? && nodes.all? { Prism::StringNode === _1 && _1.unescaped.match?(/\A[A-Z][a-z]+\z/) }
    [literal(d.first),literal(t.first),nodes.map(&:unescaped)]
  end

  def identity(mod)
    mod.body.body.grep(Prism::DefNode).filter_map do |fn|
      next if fn.receiver || fn.parameters || !(Prism::StatementsNode === fn.body) || fn.body.body.size != 1
      [fn.name.to_s,fn.body.body.first]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  facts,app,dir,ledger,*paths,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest == data["boot"]
  ns = JSON.parse(File.read(facts)).fetch("namespaces").to_h { [_1["name"],_1] }
  owner,base,consumer = paths.map do |path|
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src) == data["sources"].fetch(path)
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.first
  end
  name,role,hosts = PolyExit.targets(owner,base)
  raise unless hosts
  model,mod,concern = [owner,base,consumer].map { _1.constant_path.slice }
  raise unless PolyExit.identity(base).count { |n,v| n == name && Prism::NilNode === v } == 1
  raise unless ns.values.select { _1["includes"].include?(concern) }.map { _1["name"] } == [model]
  edges = hosts.map do |host|
    row = ns.fetch(host)
    raise unless row["includes"] == [mod] && row["prepends"].empty?
    methods = row["defined_methods"].select { !_1["singleton"] && _1["name"] == name }
    if methods.empty?
      {host:,dispatch:[mod,"instance",name],type:"nil"}
    else
      raise unless methods.one? && methods.first["parameters"].empty? && methods.first["visibility"] == "public"
      key = [host,"instance",name]
      dep = data["evidence"].select { _1["key"] == key }
      raise unless dep.one?
      decl = dep.first["after"]
      raise unless File.read(File.join(dir,host.downcase+".rbs")).lines.map(&:chomp).include?(decl)
      type = decl.split(" -> ").last
      raise unless ["::String","(::String | nil)"].include?(type)
      {host:,dispatch:key,type:}
    end
  end
  raise unless edges.any? { _1[:type]=="nil" } && edges.any? { _1[:type]!="nil" }
  rows = PolyExit.identity(consumer).select { |_,v| Prism::CallNode === v && v.slice == name && !v.receiver && !v.arguments && !v.block }
  raise unless rows.one?
  raise if File.exist?(out)
  [[model,name,edges],[concern,rows.first.first,[{dispatch:[model+"::_Record","instance",name]}]]].each do |target,selector,deps|
    key = [target,"instance",selector]
    raise if data["evidence"].any? { _1["key"] == key }
    rel = target.downcase.gsub("::","/")+".rbs"
    sig = File.read(File.join(dir,rel))
    old = sig.lines.map(&:chomp).select { _1.include?(" def #{selector}: ") && _1.end_with?(" -> untyped") }
    raise unless old.one?
    fresh = old.first.delete_suffix("untyped")+"::String?"
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig.sub(old.first,fresh))
    data["evidence"] << {key:,boot:data["boot"],before:old.first,after:fresh,origin:{paths:,role:,hosts:,edges:deps,
      assumes:"declared types exhaust stored and in-memory targets, no extra subclasses, unchanged list and ordinary lookup. Nil target raises. Withdraw on new host, override, alternate association write, or changed consumer inclusion."}}
    p [target,fresh]
  end
  File.write(out+".json",JSON.generate(data))
end
