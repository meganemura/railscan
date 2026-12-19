# frozen_string_literal: true
require_relative "short_exits"
require "rbs"

module RescueRecords
  module_function

  def record(node, rescue_node, path, indexes, data)
    return unless Prism::KeywordHashNode === node && node.elements.any?
    fields = {}
    dependencies = []
    node.elements.each do |e|
      return unless Prism::AssocNode === e && Prism::SymbolNode === e.key
      key = e.key.unescaped
      return unless /\A[a-z][a-z_0-9]*\z/.match?(key) && !fields.key?(key)
      v = e.value
      if Prism::StringNode === v
        fields[key] = "::String"
        next
      end
      return unless rescue_node && rescue_node.exceptions.one? && Prism::LocalVariableTargetNode === rescue_node.reference
      return unless Prism::CallNode === v && !v.arguments && !v.block && !v.safe_navigation? &&
        Prism::LocalVariableReadNode === v.receiver && v.receiver.name == rescue_node.reference.name
      owner = rescue_node.exceptions.first.slice.delete_prefix("::")
      hit = ShortExits.witness(v,path,indexes)
      return unless hit && hit[:call]["method_decls"] == ["::#{owner}##{v.name}"] && hit[:call]["return_type"] == "::Symbol"
      dep = [owner,"instance",v.name.to_s]
      return unless data["evidence"].one? { _1["key"] == dep && _1["after"].end_with?(" -> ::Symbol") }
      dependencies << {dep:,hit:}
      fields[key] = "::Symbol"
    end
    {fields:,dependencies:}
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out,*reports = ARGV
  require File.expand_path(counter)
  raise unless reports.size == 2
  indexes = reports.map { ShortExits.index(_1) }
  data = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  groups = Hash.new { |h,k| h[k] = [] }
  files = {}
  Dir["#{root}/**/*.rb"].sort.each do |src|
    path = src.delete_prefix("#{root}/")
    sha = files[path] = Digest::SHA256.file(src).hexdigest
    raise if path.start_with?("app/") && sha != data["sources"][path]
    tree = Prism.parse_file(src)
    raise path unless tree.success?
    walk = lambda do |node, scope|
      scope = node if Prism::RescueNode === node
      if Prism::CallNode === node
        args = node.arguments&.arguments
        if !node.receiver && !node.block && args&.one?
          row = RescueRecords.record(args.first,scope,path,indexes,data)
          hit = ShortExits.witness(node,path,indexes) if row
        end
        groups[node.name] << (hit && row.merge(path:,sha:,hit:))
      end
      node.compact_child_nodes.each { walk.call(_1,scope) }
    end
    walk.call(tree.value,nil)
  end
  raise unless (data["sources"].keys - files.keys).empty?
  groups.each do |name,edges|
    next unless edges.all? && edges.any? { _1[:dependencies].any? }
    decls = edges.flat_map { _1[:hit][:call]["method_decls"] }.uniq
    next unless decls.one? && decls.first.end_with?("##{name}")
    key = [decls.first.delete_prefix("::").split("#").first,"instance",name.to_s]
    next unless facts["namespaces"].one? { |ns| ns["name"] == key.first &&
      ns["defined_methods"].one? { !_1["singleton"] && _1["name"] == key.last && _1["visibility"] == "private" } }
    next if data["evidence"].any? { _1["key"] == key }
    next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
    before = base[key].first.overloads.first.method_type.to_s
    next unless /\A\(untyped [a-z_]\w*\)/.match?(before)
    types = edges.map { |e| "{ "+e[:fields].map { |k,t| "#{k}: #{t}" }.join(", ")+" }" }.uniq.sort
    after = before.sub("untyped","("+types.join(" | ")+")")
    RBS::Parser.parse_method_type(after)
    origin = {edges:,manifest:Digest::SHA256.hexdigest(files.to_json),
      assumes:"closed private direct calls, no external, template or reflective calls; exact rescue binding and reader premises"}
    data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
    p [key,after]
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
