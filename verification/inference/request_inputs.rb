# frozen_string_literal: true
require_relative "permit_exit"
require_relative "short_exits"

module RequestInputs
  module_function

  def record(arg)
    return unless Prism::HashNode === arg && arg.elements.any?
    keys = arg.elements.map do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key && Prism::StringNode === pair.value
      k = pair.key.unescaped
      return unless /\A[a-z][a-z0-9_]*\z/.match?(k)
      k
    end
    return unless keys.uniq == keys
    "{ " + keys.sort.map { "#{_1}: ::String" }.join(", ") + " }"
  end

  def edge(call, cls, path, indexes)
    return unless call.arguments&.arguments&.one? && !call.block && !call.safe_navigation?
    arg = call.arguments.arguments.first
    if (type = record(arg))
      return {type:, assumption:"literal constant dispatch"}
    end
    return unless cls && Prism::CallNode === arg && !arg.receiver && !arg.block && !arg.arguments
    helpers = cls.body.body.grep(Prism::DefNode).select { _1.name == arg.name }
    return unless helpers.one? && (fields = PermitExit.derive(helpers.first))
    hit = ShortExits.witness(arg,path,indexes)
    return unless hit && hit[:call]["method_decls"] == ["::#{cls.constant_path.slice}##{arg.name}"]
    target = ShortExits.witness(call,path,indexes)
    return unless target && target[:call]["method_decls"] == ["::#{call.receiver.name}.#{call.name}"]
    {type:"::ActionController::Parameters", hit:, target:, fields:}
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out,*reports = ARGV
  require File.expand_path(counter)
  raise unless reports.size == 2
  indexes = reports.map { ShortExits.index(_1) }
  data = JSON.parse(File.read(prior))
  raise unless data["boot"] == Digest::SHA256.file("#{full}/facts.json").hexdigest
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  calls = Hash.new { |h,k| h[k] = [] }
  files = {}
  Dir["#{root}/**/*.rb"].sort.each do |src|
    path = src.delete_prefix("#{root}/")
    sha = files[path] = Digest::SHA256.file(src).hexdigest
    raise if path.start_with?("app/") && sha != data["sources"][path]
    tree = Prism.parse_file(src)
    raise path unless tree.success?
    walk = lambda do |node,cls|
      cls = node if Prism::ClassNode === node
      if Prism::CallNode === node && Prism::ConstantReadNode === node.receiver
        key = [node.receiver.name.to_s,"singleton",node.name.to_s]
        if base.key?(key)
          edge = RequestInputs.edge(node, cls, path, indexes)
          calls[key] << (edge && edge.merge(path:,sha:,line:node.location.start_line))
        end
      end
      node.compact_child_nodes.each { walk.call(_1,cls) }
    end
    walk.call(tree.value,nil)
  end
  raise unless (data["sources"].keys - files.keys).empty?
  calls.each do |key, edges|
    next unless edges.all? && edges.any? { _1[:hit] } && edges.any? { !_1[:hit] }
    next if data["evidence"].any? { _1["key"] == key }
    next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
    before = base[key].first.overloads.first.method_type.to_s
    next unless /\A\(untyped(?: [a-z_]\w*)?\)/.match?(before)
    after = before.sub("untyped", "(" + edges.map { _1[:type] }.uniq.join(" | ") + ")")
    RBS::Parser.parse_method_type(after)
    origin = {edges:, manifest:Digest::SHA256.hexdigest(files.to_json),
      assumes:"all callers captured by direct constant sends, including test files; no external, reflective, alias, template or implicit calls; ordinary request Parameters#permit and fresh string literals"}
    data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
    p [key,before,after]
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
