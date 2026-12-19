# frozen_string_literal: true
require "prism"
require "digest"
require "json"
require "rbs"

# Infer the relation, not an absolute type for a public constructor.
module FrozenGateway
  module_function
  def argument(node)
    return node.name if Prism::LocalVariableReadNode === node
    return unless Prism::CallNode === node && node.name == :local_variable_get &&
      node.receiver&.slice == "binding" && !node.safe_navigation? && !node.block &&
      node.arguments&.arguments&.one? && Prism::SymbolNode === node.arguments.arguments.first
    node.arguments.arguments.first.unescaped.to_sym
  end

  def relation(program)
    ast = Prism.parse(program)
    return unless ast.success? && ast.value.statements.body.one?
    host = ast.value.statements.body.first
    outer = []
    while Prism::ModuleNode === host
      return unless Prism::ConstantReadNode === host.constant_path && Prism::StatementsNode === host.body && host.body.body.one?
      outer << host.constant_path.name
      host = host.body.body.first
    end
    return unless Prism::ClassNode === host && !host.superclass && Prism::ConstantReadNode === host.constant_path
    return unless Prism::StatementsNode === host.body
    members = host.body.body
    defs = members.grep(Prism::DefNode)
    return unless defs.none?(&:receiver) && defs.map(&:name).uniq.size == defs.size
    init = defs.find { _1.name == :initialize } or return
    return unless Prism::StatementsNode === init.body && init.parameters && init.parameters.compact_child_nodes.all? do |param|
      Prism::RequiredKeywordParameterNode === param ||
        (Prism::OptionalKeywordParameterNode === param && Prism::NilNode === param.value)
    end
    optional = init.parameters.keywords.grep(Prism::OptionalKeywordParameterNode).map(&:name)
    params = init.parameters.keywords.map(&:name)
    return if params.empty?
    return if params.include?(:binding) || defs.any? { _1.name == :binding }
    steps = init.body.body
    create = steps.first
    return unless Prism::InstanceVariableWriteNode === create && Prism::HashNode === create.value && create.value.elements.empty?
    field = create.name
    reader = field.to_s.delete_prefix("@").to_sym
    return if reader == :binding || defs.any? { _1.name == reader }
    return unless steps.last.slice == "#{field}.freeze"
    exposed = members - defs
    return unless exposed.one? && exposed.first.slice == "attr_reader :#{reader}"
    columns = {}
    steps[1...-1].each do |put|
      guard = nil
      if Prism::IfNode === put
        return unless !put.subsequent && put.statements&.body&.one?
        guard = argument(put.predicate) or return
        put = put.statements.body.first
      end
      return unless Prism::CallNode === put && put.receiver&.slice == field.to_s && put.name == :[]= && !put.block && !put.safe_navigation? && put.arguments
      key,value = put.arguments.arguments
      return unless put.arguments.arguments.size == 2 && Prism::SymbolNode === key
      name = argument(value) or return
      return unless params.include?(name) && !columns.key?(key.unescaped)
      return unless key.unescaped.match?(/\A[a-zA-Z_]\w*\z/) && guard == (optional.include?(name) ? name : nil)
      columns[key.unescaped] = name
    end
    return unless columns.values.sort == params.sort
    getters = {}
    sites = {}
    passthrough = []
    (defs - [init]).each do |fn|
      return unless Prism::StatementsNode === fn.body
      if fn.name == :to_json && fn.parameters&.slice == "*args" && fn.body.slice == "to_hash.to_json(*args)"
        passthrough << fn.name
        next
      end
      if fn.name == :to_hash && !fn.parameters && fn.body.slice == reader.to_s
        passthrough << fn.name
        next
      end
      return if fn.parameters || fn.name == reader || !fn.body.body.one?
      read = fn.body.body.first
      return unless Prism::CallNode === read && read.receiver&.slice == reader.to_s && read.name == :fetch && !read.safe_navigation? &&
        !read.block && read.arguments&.arguments&.one? && Prism::SymbolNode === read.arguments.arguments.first
      sites[fn.name] = read.location.start_offset
      getters[fn.name] = columns.fetch(read.arguments.arguments.first.unescaped) { return }
    end
    {owner:(outer+[host.constant_path.name]).join("::"),optional:,passthrough:,params:,field:,reader:,columns:,getters:,sites:,source:Digest::SHA256.hexdigest(program),
      assumes:"Single constructor and owner, standard binding, local_variable_get, attr_reader, Hash and freeze, no mutable alias or later definition"}
  end

  def emit(r, storage:)
    vars = r[:params].each_with_index.to_h { |name,i| [name,"Value#{i}"] }
    marker = ->(name) { r[:optional].include?(name) ? "?" : "" }
    shape = "{ " + r[:columns].map { |key,name| "#{marker.call(name)}#{key}: #{vars.fetch(name)}" }.join(", ") + " }"
    keyword = vars.map { |key,type| "#{marker.call(key)}#{key}: #{type}" }.join(", ")
    lines = ["class ::#{r[:owner]}[#{vars.values.join(", ")}]"]
    during = "{ " + r[:columns].map { |key,name| "?#{key}: #{vars.fetch(name)}" }.join(", ") + " }"
    lines << "  #{r[:field]}: #{storage == :partial ? during : shape}" if storage
    lines << "  def initialize: (#{keyword}) ?{ (?) -> untyped } -> void"
    lines << "  def #{r[:reader]}: () -> #{shape}"
    r[:getters].each { |name,param| lines << "  def #{name}: () -> #{vars.fetch(param)}" }
    lines << "  def to_hash: () -> #{shape}" if r[:passthrough].include?(:to_hash)
    lines << "  def to_json: (*untyped args) ?{ (?) -> untyped } -> untyped" if r[:passthrough].include?(:to_json)
    lines << "end"
    text = lines.join("\n") + "\n"
    RBS::Parser.parse_signature(text)
    text
  end
end
