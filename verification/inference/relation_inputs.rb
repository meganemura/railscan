# frozen_string_literal: true
require_relative "short_exits"
require "rbs"

module RelationInputs
  module_function

  def argument(node,path,indexes,owner,models)
    return unless Prism::CallNode === node && !node.safe_navigation? && !node.block
    reader = node.name == :where ? node.receiver : node
    return unless Prism::CallNode === reader && !reader.receiver && !reader.arguments && !reader.block
    hit = ShortExits.witness(reader,path,indexes)
    return unless hit
    associations = models.fetch(owner).fetch("associations").select { _1["name"] == reader.name.to_s }
    return unless associations.one?
    a = associations.first
    return unless a["macro"] == "has_many" && !a["held"] && a["extensions"] == [] && models.key?(a["model"])
    proxy = "::#{a["model"]}::ActiveRecord_Associations_CollectionProxy"
    return unless hit[:call]["return_type"] == proxy
    return {type:proxy,hit:,association:a} if reader == node
    return unless node.arguments&.arguments&.one? && Prism::KeywordHashNode === node.arguments.arguments.first
    query = ShortExits.witness(node,path,indexes)
    type = "::#{a["model"]}::ActiveRecord_Relation"
    return unless query && query[:call]["return_type"] == type && query[:call]["receiver_type"] == proxy
    {type:,hit:,association:a,query:}
  end

  def join(edges)
    return if edges.empty? || edges.any?(&:nil?)
    edges.map { _1.fetch(:args) }.transpose.map do |args|
      return if args.any?(&:nil?) || !args.map { _1[:association]["model"] }.uniq.one?
      types = args.map { _1.fetch(:type) }.uniq.sort
      types.one? ? types.first : "(#{types.join(" | ")})"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out,*reports = ARGV
  require File.expand_path(counter)
  raise unless reports.size == 2
  ledger = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless ledger.fetch("boot") == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  models = facts["models"].to_h { [_1["name"],_1] }
  indexes = reports.map { ShortExits.index(_1) }
  calls = Hash.new { |h,k| h[k] = [] }
  sources = Dir["#{root}/app/**/*.rb"].sort.map { _1.delete_prefix("#{root}/") }
  raise unless sources == ledger.fetch("sources").keys.sort
  sources.each do |path|
    src = "#{root}/#{path}"
    raise unless Digest::SHA256.file(src).hexdigest == facts["inputs"]["files"].fetch(path)
    tree = Prism.parse_file(src)
    raise unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).each { |n| calls[n.name.to_s] << [path,n] }
  end
  ModelCoverage.index("#{full}/sig/sigfactory").each do |key,ms|
    owner,kind,name = key
    next unless models.key?(owner) && kind == "instance" && ms.one? && ms.first.visibility == :private && ms.first.overloads.one?
    next if ledger["evidence"].any? { _1["key"] == key }
    method = ms.first.overloads.first.method_type
    next unless RBS::Types::Function === method.type
    args = method.type.required_positionals
    next unless args && args.any? && args.all? { _1.name && _1.type.to_s == "untyped" }
    before = method.to_s
    prefix = "("+args.map { "untyped #{_1.name}" }.join(", ")+")"
    next unless before.start_with?(prefix)
    edges = calls[name].map do |path,n|
      next unless !n.receiver && !n.block && n.arguments&.arguments&.size == args.size && path == models[owner]["path"]
      site = ShortExits.witness(n,path,indexes)
      next unless site && site[:call]["method_decls"] == ["::#{owner}##{name}"]
      {site:,path:,args:n.arguments.arguments.map { RelationInputs.argument(_1,path,indexes,owner,models) }}
    end
    types = RelationInputs.join(edges)
    next unless types
    after = "("+args.zip(types).map { |arg,t| "#{t} #{arg.name}" }.join(", ")+")"+before.delete_prefix(prefix)
    p [key,after]
    ledger["evidence"] << {key:,before:,after:,boot:ledger["boot"],verified:false,origin:{edges:,reports:reports.map { Digest::SHA256.file(_1).hexdigest },assumes:"direct app callers exhaustive; no reflective or external call, stable association and standard where; positional union loses correlation"}}
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(ledger))
end
