# frozen_string_literal: true

require "prism"
require "json"
require "digest"
require "active_support/inflector"

module RailsFacts
  class Catalog
    TYPES = {integer: "Integer", bigint: "Integer", string: "String", text: "String", boolean: "bool",
             float: "Float", decimal: "BigDecimal", date: "Date", datetime: "ActiveSupport::TimeWithZone",
             timestamp: "ActiveSupport::TimeWithZone", binary: "String", uuid: "String"}.freeze
    MACROS = %i[scope delegate has_many belongs_to has_one has_and_belongs_to_many attribute enum serialize store typed_store alias_attribute].freeze
    attr_reader :concerns, :models, :tables, :calls, :root, :data, :sources

    def initialize(root)
      @root = root
      @concerns = {}
      @sources = {}
      @inflections = {}
      if File.file?(File.join(root,"config/initializers/inflections.rb"))
        tree("config/initializers/inflections.rb").each do |n|
          next unless Prism::CallNode === n && n.name == :irregular
          a,b = n.arguments.arguments.map { literal(_1) }
          @inflections[a] = b if a && b
        end
      end
      @models, @tables, @calls, @data = {}, {}, [], []
      tree("db/schema.rb").each { |node| table(node) if Prism::CallNode === node && node.name == :create_table }
      Dir["app/**/*.rb", base: root].sort.each do |path|
        nodes = tree(path)
        nodes.each do |n|
          next unless Prism::CallNode === n && %i[sum count minimum maximum average].include?(n.name)
          parents = nodes.select { Prism::ClassNode === _1 || Prism::ModuleNode === _1 }.select { _1.location.start_offset < n.location.start_offset && _1.location.end_offset > n.location.end_offset }
          @calls << [site(path,n).merge(owner: parents.last&.constant_path&.slice,
            singleton: nodes.grep(Prism::DefNode).any? { _1.receiver && _1.location.start_offset < n.location.start_offset && _1.location.end_offset > n.location.end_offset }),n]
        end
        declarations(nodes.first.statements, path, [])
      end
    end

    def tree(path)
      text = File.read(File.join(root,path))
      sources[path] = Digest::SHA256.hexdigest(text)
      parse = Prism.parse(text)
      raise "#{path}: #{parse.errors.first.message}" unless parse.success?
      nodes = [parse.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes
    end

    def site(path,node)
      {path:, line: node.location.start_line, offset: node.location.start_offset, sha: sources[path]}
    end

    def singular(name)
      @inflections.key(name) || name.singularize
    end

    def literal(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped
      when Prism::TrueNode then true
      when Prism::FalseNode then false
      end
    end

    def options(node)
      args = node.arguments&.arguments || []
      args.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode).to_h do |pair|
        [literal(pair.key), literal(pair.value) || (pair.value.is_a?(Prism::FalseNode) ? false : :dynamic)]
      end
    end

    def table(node)
      key = literal(node.arguments&.arguments&.first)
      return unless key && Prism::BlockNode === node.block
      columns = tables[key] = {}
      opts = options(node)
      unless opts["id"] == false || opts.key?("primary_key")
        columns["id"] = site("db/schema.rb",node).merge(type: TYPES[opts.fetch("id","bigint").to_sym], null: false)
      end
      node.block.body&.body&.grep(Prism::CallNode)&.each do |call|
        next if %i[index foreign_key check_constraint].include?(call.name)
        column = literal(call.arguments&.arguments&.first)
        next unless column
        settings = options(call)
        type = TYPES[call.name] unless settings["array"]
        columns[column] = site("db/schema.rb",call).merge(type:, null: settings["null"] != false)
      end
    end

    def declarations(body,path,nesting)
      return unless Prism::StatementsNode === body
      body.body.each do |node|
        case node
        when Prism::ClassNode, Prism::ModuleNode
          raw = node.constant_path.slice
          names = (raw.start_with?("::") ? [] : nesting) + [raw.delete_prefix("::")]
          if Prism::ClassNode === node && %w[ActiveRecord::Base ApplicationRecord].include?(node.superclass&.slice&.delete_prefix("::"))
            model(names.join("::"),node,path)
          end
          if Prism::ModuleNode === node && Prism::StatementsNode === node.body
            concerns[names.join("::")] = [path,node.body.body.grep(Prism::CallNode)]
          end
          declarations(node.body,path,names)
        when Prism::ConstantWriteNode
          value = node.value
          next unless Prism::CallNode === value && value.name == :define && value.receiver&.slice == "Data"
          data << [site(path,node), (nesting+[node.name.to_s]).join("::"),value]
        end
      end
    end

    def model(name,node,path)
      body = node.body&.body || []
      table = name.tableize.tr("/", "_")
      table = @inflections.fetch(name.demodulize.underscore, name.demodulize.tableize) unless tables.key?(table)
      macros = []
      body.grep(Prism::CallNode).each do |call|
        table = literal(call.arguments.arguments.first) if call.name == :table_name=
        next if call.receiver || !MACROS.include?(call.name)
        args = call.arguments&.arguments || []
        names = call.name == :delegate ? args.reject { Prism::KeywordHashNode === _1 } : [args.first]
        names.each { |arg| macros << [site(path,call),call,literal(arg),options(call)] }
      end
      models[name] = {body:, site: site(path,node),table:,macros:,defs: body.grep(Prism::DefNode).map { _1.name.to_s }}
    end
  end
end
