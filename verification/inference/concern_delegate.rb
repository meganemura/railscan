# frozen_string_literal: true
require_relative "aligned_exit"

module ConcernDelegate
  module_function
  def parse(src)
    tree = Prism.parse(src)
    return unless tree.success?
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    blocks = mod.body.body.grep(Prism::CallNode).select { _1.name == :included && !_1.receiver && !_1.arguments }
    return unless blocks.one? && Prism::BlockNode === blocks.first.block && Prism::StatementsNode === blocks.first.block.body
    ds = blocks.first.block.body.body.grep(Prism::CallNode).select { _1.name == :delegate }
    return unless ds.one? && !ds.first.receiver && !ds.first.block
    args = ds.first.arguments&.arguments.to_a
    return unless args.size == 2 && Prism::SymbolNode === args.first && Prism::KeywordHashNode === args.last && args.last.elements.one?
    to = args.last.elements.first
    return unless Prism::AssocNode === to && Prism::SymbolNode === to.key && to.key.unescaped == "to" && Prism::SymbolNode === to.value
    [mod.constant_path.slice,args.first.unescaped,to.value.unescaped,ds.first.location.start_offset]
  end

  def join(rows)
    return unless rows.size == 2 && rows.all? { _1.size == 1 }
    a,b = rows.flatten
    return unless a.match?(/\A::[A-Z]\w*\z/) && b == a+"?"
    b
  end
end

if $PROGRAM_NAME == __FILE__
  facts,app,path,dir,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest == data["boot"]
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src) == data["sources"].fetch(path)
  mod,name,reader,site = ConcernDelegate.parse(src)
  raise unless site
  hosts = JSON.parse(File.read(facts)).fetch("namespaces").select { _1["includes"].include?(mod) }
  raise if hosts.empty? || File.exist?(out)
  contracts = AlignedExit.contracts(dir)
  files = {}
  hosts.each do |ns|
    owner = ns.fetch("name")
    raise unless owner.match?(/\A[A-Z][a-z]+\z/) && ns["prepends"].empty?
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"] == key }
    methods = ns["defined_methods"].select { _1["name"] == name && !_1["singleton"] }
    raise unless methods.one? && methods.first["parameters"] == [%w[rest *],%w[keyrest **],%w[block &]]
    rel = owner.downcase+".rbs"
    sig = File.read(File.join(dir,rel))
    old = "  def #{name}: (*untyped, **untyped) ?{ (?) -> untyped } -> untyped"
    raise unless sig.lines.map(&:chomp).count(old) == 1 && sig.lines.include?("  include ::#{mod}\n")
    assoc = [owner,"instance",reader]
    types = contracts.fetch(assoc)[:types]
    raise unless types.one? && types.first.match?(/\A::[A-Z]\w*\?\z/)
    model = types.first.delete_prefix("::").delete_suffix("?")
    keys = %w[_Record _Unsaved].map { [model+"::"+_1,"instance",name] }
    result = ConcernDelegate.join(keys.map { contracts.fetch(_1)[:types] }) or raise "open"
    fresh = old.delete_suffix("untyped")+result
    files[rel] = sig.sub(old,fresh)
    data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,site:,mod:,edges:([assoc]+keys).map { |k| {dispatch:k,contract:contracts[k]} },
      assumes:"standard delegate, absent target raises, nil has no matching method, generated zero-argument column readers cover persisted and unsaved states. Revoke on lookup, state contract, host set or macro change. Anonymous input types stay open."}}
    p [owner,fresh]
  end
  FileUtils.mkdir_p(out)
  files.each { |rel,s| File.write(File.join(out,rel),s) }
  File.write(out+".json",JSON.generate(data))
end
