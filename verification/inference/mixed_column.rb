# frozen_string_literal: true
require_relative "short_exits"
require "rbs"

module MixedColumn
  module_function

  def column(routes,field,model)
    return unless routes&.any? && model
    attrs = model.fetch("attributes").select { _1["name"] == field }
    return unless attrs.one? && attrs.first["reads"] == "::String" &&
      attrs.first["type"] == "ActiveModel::Type::String"
    return unless routes.all? do |edge|
      edge[:model] == model["name"] && edge[:field] == field &&
        [:reader,:distinct_pluck].include?(edge[:mode])
    end
    return unless routes.map { _1[:mode] }.uniq.size == 2
    element = attrs.first["null"] == false ? "::String" : "::String?"
    {type:"(::String | nil | ::Array[#{element}])",attribute:attrs.first}
  end

  def route(call,path,owner,ledger,indexes,fn,models)
    return unless call.arguments&.arguments&.one? && !call.block && !call.safe_navigation?
    arg = call.arguments.arguments.first
    return unless Prism::CallNode === arg && !arg.block && !arg.safe_navigation?
    if !arg.receiver && !arg.arguments
      hit = ShortExits.witness(arg,path,indexes)
      return unless hit && hit[:call]["method_decls"] == ["::#{owner}::_Record##{arg.name}"]
      return {model:owner,mode: :reader,field:arg.name.to_s,hit:}
    end
    return unless arg.name == :pluck && arg.arguments&.arguments&.one?
    sym = arg.arguments.arguments.first
    distinct = arg.receiver
    return unless Prism::SymbolNode === sym && Prism::CallNode === distinct && distinct.name == :distinct &&
      !distinct.safe_navigation? && !distinct.arguments && !distinct.block && Prism::LocalVariableReadNode === distinct.receiver
    param = distinct.receiver.name
    return unless fn.parameters&.requireds&.first&.name == param && distinct.receiver.depth == 1
    return if fn.breadth_first_search { |n| n.respond_to?(:name) && n.name == param && n.type.to_s.start_with?("local_variable") && !n.is_a?(Prism::LocalVariableReadNode) }
    prior = ledger.fetch("evidence").select { |e| e["key"].last == fn.name.to_s && e.dig("origin","edges")&.first&.key?("args") }
    return unless prior.one? && models.one? { _1["name"] == prior.first["key"].first && _1["path"] == path }
    tuples = prior.first["origin"]["edges"].map { |e| e["args"].map { _1.fetch("type") } }
    return unless tuples.any? && tuples.all? { |t| ["::#{owner}::ActiveRecord_Relation","::#{owner}::ActiveRecord_Associations_CollectionProxy"].include?(t.first) }
    {model:owner,mode: :distinct_pluck,field:sym.unescaped,tuples:,dependency:prior.first["key"]}
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out,*reports = ARGV
  require File.expand_path(counter)
  raise unless reports.size == 2
  ledger = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless ledger["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  indexes = reports.map { ShortExits.index(_1) }
  calls = Hash.new { |h,k| h[k] = [] }
  paths = Dir["#{root}/app/**/*.rb"].sort.map { _1.delete_prefix("#{root}/") }
  raise unless paths == ledger["sources"].keys.sort
  paths.each do |path|
    src = "#{root}/#{path}"
    raise unless Digest::SHA256.file(src).hexdigest == facts["inputs"]["files"].fetch(path)
    tree = Prism.parse_file(src)
    raise unless tree.success?
    walk = lambda do |n,fn|
      fn = n if Prism::DefNode === n
      calls[n.name.to_s] << [path,n,fn] if Prism::CallNode === n
      n.compact_child_nodes.each { walk.call(_1,fn) }
    end
    walk.call(tree.value,nil)
  end
  ModelCoverage.index("#{full}/sig/sigfactory").each do |key,ms|
    owner,kind,name = key
    next unless kind == "singleton" && calls[name].size >= 2 && ms.one? && ms.first.overloads.one?
    before = ms.first.overloads.first.method_type.to_s
    next unless before.match?(/\A\(untyped \w+\)/) && ledger["evidence"].none? { _1["key"] == key }
    routes = calls[name].map do |path,call,fn|
      site = ShortExits.witness(call,path,indexes)
      next unless fn && site && site[:call]["method_decls"] == ["::#{owner}.#{name}"]
      MixedColumn.route(call,path,owner,ledger,indexes,fn,facts["models"])&.merge(site:,path:)
    end
    next if routes.any?(&:nil?)
    result = MixedColumn.column(routes,routes.first[:field],facts["models"].find { _1["name"] == owner })
    next unless result
    after = before.sub("(untyped ","(#{result[:type]} ")
    origin = result.merge(routes:,reports:reports.map { Digest::SHA256.file(_1).hexdigest },
      assumes:"conditional on direct app calls only; public external callers unknown; standard distinct queries DB without projection override or outer joins, ordinary reader may be nil")
    ledger["evidence"] << {key:,boot:ledger["boot"],before:,after:,origin:,verified:false}
    p [key,after]
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(ledger))
end
