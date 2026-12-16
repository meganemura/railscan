# frozen_string_literal: true
# rbs_inline: enabled

require_relative "outline"

module Sigfactory
  # Read the modules RSpec includes in example groups. Only follow loads
  # the text names in the checked files. Running a helper can change the
  # database, so only the ordinary boot can supply a module's methods.
  class SpecMixins
    # @rbs @modules: Set[String]
    # @rbs @rules: Hash[String, Array[Rule]]
    # @rbs @loads: Hash[String, Array[String]]
    # @rbs @groups: Hash[String, [Array[String], Symbol?]]

    Rule = Data.define(
      :name, #: String
      :type #: Symbol?
    )

    attr_reader :refusals #: Array[[String, Facts::Untyped]]

    # @rbs facts: Facts
    def initialize(facts) #: void
      @modules = (facts.namespaces + (facts.outside || []).filter_map { _1.namespace if _1.library })
                 .select { _1.kind == "module" }.to_set(&:name) #: Set[String]
      @rules = {} #: Hash[String, Array[Rule]]
      @loads = {} #: Hash[String, Array[String]]
      @groups = {} #: Hash[String, [Array[String], Symbol?]]
      @refusals = []
    end

    # The order matters. A helper loaded below a group is no evidence
    # about what was available when the group was defined.
    # @rbs path: String
    # @rbs text: String
    # @rbs checked: Set[String]
    #: (String, String, Set[String]) -> void
    def read(path, text, checked)
      return unless path.start_with?("spec/") && path.end_with?(".rb")

      parsed = Prism.parse(text)
      return unless parsed.success?

      loads = [] #: Array[String]
      parsed.value.statements.body.each do |node|
        next unless node.is_a?(Prism::CallNode)

        if node.name == :require && !node.receiver && (file = node.arguments&.arguments&.first).is_a?(Prism::StringNode)
          loads << "spec/#{file.unescaped.delete_suffix(".rb")}.rb"
        elsif node.name == :each
          loads.concat(support_files(node, checked))
        elsif node.name == :configure && node.receiver&.slice == "RSpec"
          configure(path, node)
        elsif (line = Specs.opening(node))
          @groups[Specs.name(path, line)] = [loads.dup, group_type(node)]
        end
      end
      @loads[path] = loads
    end

    # A sorted glob that requires every file in it is another spelling
    # of a list of requires. Expand it against checked paths only.
    # @rbs node: Prism::CallNode
    # @rbs checked: Set[String]
    #: (Prism::CallNode, Set[String]) -> Array[String]
    def support_files(node, checked)
      none = [] #: Array[String]
      sort = node.receiver
      return none unless sort.is_a?(Prism::CallNode) && sort.name == :sort && !sort.block && !sort.arguments

      glob = sort.receiver
      return none unless glob.is_a?(Prism::CallNode) && glob.name == :glob && glob.receiver&.slice == "Rails.root" && !glob.block
      args = glob.arguments&.arguments
      return none unless args && args.one? && (pattern = args.first).is_a?(Prism::StringNode)

      block = node.block
      return none unless block.is_a?(Prism::BlockNode) && (body = block.body).is_a?(Prism::StatementsNode)
      variable = parameter(block)
      return none unless variable && body.body.one? && (call = body.body.first).is_a?(Prism::CallNode)
      return none unless !call.receiver && call.name == :require && call.arguments&.slice == variable && !call.block

      checked.select { File.fnmatch?(pattern.unescaped, _1, File::FNM_PATHNAME) }.sort
    end

    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> String?
    def parameter(block)
      params = block.parameters
      return unless params.is_a?(Prism::BlockParametersNode) && (list = params.parameters)
      return unless list.compact_child_nodes.one? && (arg = list.requireds.first).is_a?(Prism::RequiredParameterNode)

      arg.name.to_s
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def group_type(node)
      return unless node.is_a?(Prism::CallNode) && (hash = node.arguments&.arguments&.last).is_a?(Prism::KeywordHashNode)
      return unless hash.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }

      keys = hash.elements.select { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) && _1.key.unescaped == "type" }
      return unless keys.one? && (pair = keys.first).is_a?(Prism::AssocNode) && (value = pair.value).is_a?(Prism::SymbolNode)

      value.unescaped.to_sym
    end

    # @rbs path: String
    # @rbs node: Prism::CallNode
    #: (String, Prism::CallNode) -> void
    def configure(path, node)
      block = node.block
      return unless block.is_a?(Prism::BlockNode) && (var = parameter(block)) && (body = block.body).is_a?(Prism::StatementsNode)

      body.breadth_first_search do |call|
        next false unless call.is_a?(Prism::CallNode) && call.name == :include && call.receiver&.slice == var

        args = call.arguments&.arguments || []
        mod = args.first
        name = mod && Outline.written(mod)&.delete_prefix("::")
        type = group_type(call)
        reason = if !body.body.include?(call) || call.block
                   "the include is not a direct statement in the configuration"
                 elsif !name
                   "the module is not a literal constant"
                 elsif args.size != 1 && !(args.size == 2 && type && (filter = args.last).is_a?(Prism::KeywordHashNode) && filter.elements.one?)
                   "the filter is not a literal type"
                 elsif !@modules.include?(name)
                   "the booted app did not report this module"
                 end
        if reason
          @refusals << [path, Facts::Untyped.new(subject: "include #{name} at line #{call.location.start_line}", reason: reason, fix: nil, library: nil)]
        elsif name
          rows = @rules[path] ||= [] #: Array[Rule]
          rows << Rule.new(name: name, type: type)
        end
        false
      end
    end

    # Nested groups inherit the outer group's modules through their
    # superclass. A type inferred from a folder is not literal metadata.
    # @rbs outlines: Array[Outline::Namespace]
    #: (Array[Outline::Namespace]) -> Array[Outline::Namespace]
    def apply(outlines)
      return outlines if @rules.empty?

      outlines.map do |host|
        group = @groups[host.name] or next host
        files, type = group
        seen = Set.new #: Set[String]
        includes = [] #: Array[Outline::Reference]
        pending = files.dup
        while (file = pending.shift)
          next unless seen.add?(file)

          pending.concat(@loads[file] || [])
          @rules[file]&.each do |rule|
            next if rule.type && rule.type != type

            includes << Outline::Reference.new(path: "::#{rule.name}", nesting: [])
          end
        end
        host.with(includes: includes | host.includes)
      end
    end
  end
end
