# frozen_string_literal: true
require_relative "exit_ledger"

module ExceptionInputs
  module_function

  def derive(cls)
    body = cls.body.body
    defs = body.grep(Prism::DefNode).select { _1.name == :initialize && !_1.receiver }
    return unless defs.one?
    init = defs.first
    return unless Prism::StatementsNode === init.body && init.parameters&.requireds&.one?
    write = init.body.body.first
    return unless Prism::InstanceVariableWriteNode === write
    conv = write.value
    return unless Prism::CallNode === conv && conv.name == :to_sym && !conv.block && !conv.arguments &&
      Prism::LocalVariableReadNode === conv.receiver && conv.receiver.name == init.parameters.requireds.first.name
    name = write.name.to_s.delete_prefix("@")
    readers = body.grep(Prism::CallNode).select { |n| !n.receiver && n.name == :attr_reader &&
      n.arguments&.arguments&.any? { Prism::SymbolNode === _1 && _1.unescaped == name } }
    return unless readers.one?
    nodes = [cls]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| n.respond_to?(:name) && n.name == write.name && n != write && !n.is_a?(Prism::InstanceVariableReadNode) }
    calls = nodes.grep(Prism::CallNode).select { _1.name == :new }
    return if calls.empty?
    factories = body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression && Prism::StatementsNode === _1.body }
      .flat_map { _1.body.body.grep(Prism::DefNode) }
    edges = calls.map do |call|
      arg = call.arguments&.arguments&.first
      return unless !call.receiver && !call.block && Prism::SymbolNode === arg
      fn = factories.find { |f| !f.receiver && Prism::StatementsNode === f.body && f.body.body == [call] }
      return unless fn
      {name:fn.name,line:call.location.start_line,symbol:arg.unescaped}
    end
    {reader:name, input:init.parameters.requireds.first.name.to_s, edges:, line:write.location.start_line,
      premise:"all instances from these factories only; standard Symbol#to_sym, Exception initialization and attr_reader; no external construction, allocate, raise Class, deserialization or later writes"}
  end
end

if $PROGRAM_NAME == __FILE__
  root,full,counter,prior,out = ARGV
  require File.expand_path(counter)
  data = JSON.parse(File.read(prior))
  file = "#{full}/facts.json"
  raise unless data["boot"] == Digest::SHA256.file(file).hexdigest
  facts = JSON.parse(File.read(file))
  base = ModelCoverage.index("#{full}/sig/sigfactory")
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/models/")
    src = "#{root}/#{path}"
    raise unless sha == Digest::SHA256.file(src).hexdigest && sha == facts["inputs"]["files"][path]
    tree = Prism.parse_file(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      ns = facts["namespaces"].select { _1["name"] == owner }
      next unless ns.one? && ns.first["superclass"] == "StandardError" && Prism::StatementsNode === cls.body
      next if facts["namespaces"].any? { _1["superclass"] == owner }
      fields = ExceptionInputs.derive(cls)
      next unless fields
      ["initialize",fields[:reader]].each do |name|
        key = [owner,"instance",name]
        next unless ns.first["defined_methods"].one? { !_1["singleton"] && _1["name"] == name }
        next if data["evidence"].any? { _1["key"] == key }
        next unless base[key].one? && base[key].first.overloads.one? && !base[key].first.overloading?
        before = base[key].first.overloads.first.method_type.to_s
        after = if name == "initialize"
          next unless before.start_with?("(untyped #{fields[:input]},")
          before.sub("untyped","::Symbol")
        else
          next unless before.end_with?(" -> untyped")
          before.delete_suffix("untyped")+"::Symbol"
        end
        RBS::Parser.parse_method_type(after)
        origin = {path:,sha:,fields:,assumes:fields.fetch(:premise)}
        data["evidence"] << {key:,boot:data["boot"],before:,after:,origin:,verified:false}
        p [key,after,fields[:edges].size]
      end
    end
  end
  Dir.mkdir(out)
  File.write("#{out}/evidence.json",JSON.pretty_generate(data))
end
