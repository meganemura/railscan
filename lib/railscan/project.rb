# frozen_string_literal: true
# rbs_inline: enabled

require "steep"
require_relative "diagnosis"
require_relative "registry"

module Railscan
  # Type checks a project from its Steepfile, in process, the way `steep
  # check` does, and hands back each diagnostic with the registry call it
  # sits on. Steep's type check service is not a public API, so this file is
  # the one place that touches it.
  class Project
    # The diagnostics about a call's arguments. Any other diagnostic is about
    # something else, even when it sits inside the arguments.
    ARGUMENT_DIAGNOSTICS = [
      "Ruby::ArgumentTypeMismatch",
      "Ruby::UnresolvedOverloading",
      "Ruby::UnexpectedKeywordArgument",
      "Ruby::UnexpectedPositionalArgument",
      "Ruby::InsufficientPositionalArguments"
    ].freeze #: Array[String]

    # A key or a value reaches its call through these nodes only.
    ARGUMENT_PARTS = %i[pair kwargs hash].freeze #: Array[Symbol]

    SEVERITIES = { 1 => "error", 2 => "warning" }.freeze #: Hash[Integer, String]

    # The app has no Steepfile, so there is nothing to type check.
    class NoSteepfile < StandardError; end

    attr_reader :root #: String

    # @rbs root: String
    def initialize(root) #: void
      @root = File.expand_path(root)
      steepfile = File.join(@root, "Steepfile")
      raise NoSteepfile, "there is no Steepfile in #{@root}" unless File.file?(steepfile)

      # Steep logs its own reasoning; railscan prints diagnostics only.
      Steep.logger.level = ::Logger::FATAL
      @steep = Steep::Project.new(steepfile_path: Pathname(steepfile))
      Steep::Project::DSL.parse(@steep, File.read(steepfile, encoding: "UTF-8"), filename: steepfile)
      @service = Steep::Services::TypeCheckService.new(project: @steep)
    end

    # Every error and warning of the given files, or of every file the
    # Steepfile names, with the call each argument diagnostic sits on.
    # @rbs paths: Array[String]
    #: (?Array[String]) -> Array[[Diagnostic, Call?]]
    def diagnostics(paths = [])
      changes = load
      wanted = paths.map { relative(_1) }
      found = [] #: Array[[Diagnostic, Call?]]
      changes.keys.sort.each do |path|
        next unless wanted.empty? || wanted.include?(path.to_s)

        if path.extname == ".rbs"
          found.concat(signature_diagnostics(path))
        else
          found.concat(source_diagnostics(path))
        end
      end
      found
    end

    # Whether some target of the Steepfile reads the signature file.
    # @rbs path: String
    #: (String) -> bool
    def reads?(path) = @steep.targets.any? { _1.possible_signature_file?(Pathname(path)) }

    # The library signatures (core, the Steepfile's libraries, and the RBS
    # collection) of each target that reads the signature file, or of every
    # target when none does: what a signature written there can name.
    # @rbs path: String
    #: (String) -> Array[RBS::EnvironmentLoader]
    def libraries(path)
      readers = @steep.targets.select { _1.possible_signature_file?(Pathname(path)) }
      (readers.empty? ? @steep.targets : readers).map(&:new_env_loader)
    end

    private

    #: () -> Hash[Pathname, Array[untyped]]
    def load
      changes = {} #: Hash[Pathname, Array[untyped]]
      Dir.glob("**/*.{rb,rbs}", base: @root).each do |file|
        path = Pathname(file)
        next unless @steep.targets.any? { _1.possible_source_file?(path) || _1.possible_signature_file?(path) }

        changes[path] = [Steep::Services::ContentChange.string(File.read(File.join(@root, file), encoding: "UTF-8"))]
      end
      @service.update(changes: changes)
      changes
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[[Diagnostic, Call?]]
    def signature_diagnostics(path)
      found = [] #: Array[[Diagnostic, Call?]]
      @steep.targets.each do |target|
        next unless target.possible_signature_file?(path)

        @service.validate_signature(path: path, target: target)
        diagnostics = @service.signature_validation_diagnostics.fetch(target.name)[path] or next
        diagnostics.each do |diagnostic|
          location = diagnostic.location
          found << [build(path, location.start_line, location.start_column, "error", diagnostic), nil]
        end
      end
      found
    end

    # @rbs path: Pathname
    #: (Pathname) -> Array[[Diagnostic, Call?]]
    def source_diagnostics(path)
      target = @steep.target_for_source_path(path) or return []
      diagnostics = @service.typecheck_source(path: path, target: target) || []
      file = @service.source_files.fetch(path)
      typing = file.typing
      parents = parents_of(typing && file.node)
      formatter = Steep::Diagnostic::LSPFormatter.new(target.code_diagnostics_config)
      diagnostics.filter_map do |diagnostic|
        severity = SEVERITIES[formatter.severity_for(diagnostic)] or next
        location = diagnostic.location
        line = location.is_a?(RBS::Location) ? location.start_line : location.first_line
        column = location.is_a?(RBS::Location) ? location.start_column : location.column
        self_type = ->(node) { self_type_at(path, target, file.content, node) } #: ^(untyped) -> String?
        call = typing && call_of(diagnostic, typing, parents, self_type)
        [build(path, line, column, severity, diagnostic), call]
      end
    end

    # @rbs path: Pathname
    # @rbs line: Integer
    # @rbs column: Integer
    # @rbs severity: String
    # @rbs diagnostic: untyped
    #: (Pathname, Integer, Integer, String, untyped) -> Diagnostic
    def build(path, line, column, severity, diagnostic)
      Diagnostic.new(
        path: path.to_s, line: line, column: column, severity: severity,
        id: diagnostic.diagnostic_code, message: diagnostic.header_line,
        model: nil, kind: nil, name: nil, suggestion: nil
      )
    end

    # The registry call an argument diagnostic is about: the call itself,
    # or the call whose argument, keyword, or value the diagnostic names.
    # @rbs diagnostic: untyped
    # @rbs typing: untyped
    # @rbs parents: Hash[untyped, untyped]
    # @rbs self_type: ^(untyped) -> String?
    #: (untyped, untyped, Hash[untyped, untyped], ^(untyped) -> String?) -> Call?
    def call_of(diagnostic, typing, parents, self_type)
      return nil unless ARGUMENT_DIAGNOSTICS.include?(diagnostic.diagnostic_code)

      node = diagnostic.node
      until node.nil? || call?(node)
        parent = parents[node]
        return nil unless parent && (ARGUMENT_PARTS.include?(parent.type) || call?(parent))
        return nil if call?(parent) && parent.children[0].equal?(node)

        node = parent
      end
      node && call(node, typing, self_type)
    end

    # @rbs node: untyped
    #: (untyped) -> bool
    def call?(node)
      %i[send csend].include?(node.type) && Registry::BY_NAME.key?(node.children[1].to_s)
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    # @rbs self_type: ^(untyped) -> String?
    #: (untyped, untyped, ^(untyped) -> String?) -> Call?
    def call(node, typing, self_type)
      receiver = typing.call_of(node: node).receiver_type.to_s
      # A call with no receiver reports its receiver as `self`. What self is
      # there, such as the relation a scoped association's lambda runs on,
      # is known only to the context Steep built at that place.
      receiver = self_type.call(node) || receiver if receiver == "self"
      arguments = node.children.drop(2).flat_map { arguments_of(_1, typing) }
      Call.new(method: node.children[1].to_s, receiver: receiver, arguments: arguments)
    rescue Steep::Typing::UnknownNodeError
      nil
    end

    # The type of self at a node. Steep keeps the context of one place
    # only, the cursor it is given, so the file is checked again with the
    # cursor on the node.
    # @rbs path: Pathname
    # @rbs target: untyped
    # @rbs content: String
    # @rbs node: untyped
    #: (Pathname, untyped, String, untyped) -> String?
    def self_type_at(path, target, content, node)
      signatures = @service.signature_services.fetch(target.name)
      subtyping = signatures.current_subtyping or return nil
      source = Steep::Source.parse(content, path: path, factory: subtyping.factory)
      typing = Steep::Services::TypeCheckService.type_check(
        source: source, subtyping: subtyping, constant_resolver: signatures.latest_constant_resolver,
        cursor: node.location.expression.begin_pos
      )
      typing.cursor_context.context&.self_type&.to_s
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> Array[Argument]
    def arguments_of(node, typing)
      case node.type
      when :sym
        [Argument.new(keyword: nil, symbol: node.children[0].to_s, type: "::Symbol", at: place(node), value_at: place(node))]
      when :kwargs, :hash
        node.children.filter_map do |pair|
          next unless pair.type == :pair && pair.children[0].type == :sym

          key, value = pair.children
          Argument.new(keyword: key.children[0].to_s, symbol: nil, type: type_of(value, typing), at: place(key), value_at: place(value))
        end
      else
        [Argument.new(keyword: nil, symbol: nil, type: type_of(node, typing), at: place(node), value_at: place(node))]
      end
    end

    # @rbs node: untyped
    # @rbs typing: untyped
    #: (untyped, untyped) -> String
    def type_of(node, typing)
      typing.type_of(node: node).to_s
    rescue Steep::Typing::UnknownNodeError
      "untyped"
    end

    # @rbs node: untyped
    #: (untyped) -> [Integer, Integer]
    def place(node)
      expression = node.location.expression
      [expression.line, expression.column]
    end

    # @rbs root: untyped
    #: (untyped) -> Hash[untyped, untyped]
    def parents_of(root)
      # Parser's nodes compare by structure, so two equal calls in different
      # places would share one parent.
      parents = {} #: Hash[untyped, untyped]
      parents.compare_by_identity
      queue = [root].compact
      until queue.empty?
        node = queue.shift
        node.children.each do |child|
          next unless child.is_a?(::Parser::AST::Node)

          parents[child] = node
          queue << child
        end
      end
      parents
    end

    # @rbs path: String
    #: (String) -> String
    def relative(path)
      full = File.expand_path(path, Dir.pwd)
      full.start_with?("#{@root}/") ? full.delete_prefix("#{@root}/") : path
    end
  end
end
