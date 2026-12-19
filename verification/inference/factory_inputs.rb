# frozen_string_literal: true
require_relative "short_exits"
require "rbs"

module FactoryInputs
  module_function

  def resolve(node, stack, path, ledger)
    if Prism::LocalVariableReadNode === node
      return unless node.depth.zero?
      scope = stack.reverse.find { Prism::BlockNode === _1 || Prism::DefNode === _1 }
      return unless scope && !scope.parameters && Prism::StatementsNode === scope.body
      nodes = [scope]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      writes = nodes.select { |n| n.respond_to?(:name) && n.name == node.name &&
        n.type.to_s.start_with?("local_variable") && !n.is_a?(Prism::LocalVariableReadNode) }
      write = writes.first
      return unless writes.one? && Prism::LocalVariableWriteNode === write &&
        scope.body.body.include?(write) && write.location.end_offset < node.location.start_offset
      node = write.value
    end
    return unless Prism::CallNode === node && !node.block && !node.safe_navigation?
    if node.name == :new && Prism::ConstantReadNode === node.receiver
      args = node.arguments&.arguments || []
      return unless args.empty? || (args.one? && Prism::KeywordHashNode === args.first)
      return {types:["::#{node.receiver.name}"],constructor:node.location.start_line}
    end
    return if node.receiver || node.arguments
    cls = stack.reverse.find { Prism::ClassNode === _1 }
    return unless cls && stack.none? { Prism::BlockNode === _1 }
    fn = stack.reverse.find { Prism::DefNode === _1 }
    return unless fn && !fn.receiver
    hits = ledger["evidence"].select do |e|
      deps = e.dig("origin","fields","dependencies")
      e["key"].first == cls.constant_path.slice && e.dig("origin","path") == path &&
        deps.is_a?(Array) && deps.any? && deps.all? { _1["key"].last == node.name.to_s }
    end
    return unless hits.one?
    deps = hits.first.dig("origin","fields","dependencies")
    {types:deps.map { _1.fetch("result") },dispatch:hits.first["key"]}
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out,*reports = ARGV
  require File.expand_path(counter)
  raise unless reports.size == 2
  indexes = reports.map { ShortExits.index(_1) }
  ledger = JSON.parse(File.read(prior))
  raise unless ledger["boot"] == Digest::SHA256.file("#{full}/facts.json").hexdigest
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  groups = Hash.new { |h,k| h[k] = [] }
  files = {}
  Dir["#{root}/**/*.rb"].sort.each do |src|
    path = src.delete_prefix("#{root}/")
    sha = files[path] = Digest::SHA256.file(src).hexdigest
    raise if path.start_with?("app/") && sha != ledger["sources"][path]
    tree = Prism.parse_file(src)
    raise path unless tree.success?
    walk = lambda do |node, stack|
      if Prism::CallNode === node
        args = node.arguments&.arguments
        edge = FactoryInputs.resolve(args.first,stack,path,ledger) if args && !node.block && args.size == 2
        groups[node.name] << (edge && edge.merge(path:,sha:,line:node.location.start_line,
          witness:ShortExits.witness(node,path,indexes)))
      end
      node.compact_child_nodes.each { walk.call(_1,stack+[node]) }
    end
    walk.call(tree.value,[])
  end
  raise unless (ledger["sources"].keys - files.keys).empty?
  groups.each do |name,edges|
    next unless edges.all? && edges.any? { _1[:dispatch] }
    decls = edges.filter_map { _1.dig(:witness,:call,"method_decls") }.flatten.uniq
    next unless decls.one? && decls.first.end_with?("##{name}")
    key = [decls.first.delete_prefix("::").split("#").first,"instance",name.to_s]
    next if ledger["evidence"].any? { _1["key"] == key }
    next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
    before = base[key].first.overloads.first.method_type.to_s
    next unless before.start_with?("(untyped ")
    types = edges.flat_map { _1[:types] }.uniq.sort
    next unless types.all? { |type| base.key?([type.delete_prefix("::"),"singleton","new"]) }
    after = before.sub("untyped","("+types.join(" | ")+")")
    RBS::Parser.parse_method_type(after)
    origin = {edges:,manifest:Digest::SHA256.hexdigest(files.to_json),
      assumes:"superset of all direct same-name sends; no external, alias, dynamic, template, implicit or super edges; standard lexical constructors, closed subclass dispatch per dependencies"}
    ledger["evidence"] << {key:,boot:ledger["boot"],before:,after:,origin:,verified:false}
    p [key,edges.size,after]
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(ledger))
end
