# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Research (SIGFACTORY_FINITE_SENDS=1): a send, public_send, or __send__
  # whose name the text settles to a finite set of literals. Pure: the
  # checked texts in, each closed send site out. It knows Prism and nothing
  # of the checker, the facts, or Rails.
  #
  # A type is written only where every name the send can take is in the
  # text. The allowlist is a literal array or %i/%w list that is iterated
  # and never mutated, a frozen constant array of literals that is never
  # mutated or reopened, interpolation of a literal prefix or suffix over
  # such a set, or a parameter whose every call is seen and passes a
  # literal. A keyword parameter counts only when each call passes a
  # symbol, a missing keyword's default is a symbol, nothing in the def
  # can rebind it, and a send whose receiver is another send closes both
  # names. A name from input, a mutable or reopened constant, a send whose
  # name is a define_method parameter, `**` forwarding, or a set the texts
  # do not close stays open.
  module FiniteSends
    SENDS = %w[send public_send __send__].freeze #: Array[String]
    DEFINERS = %w[define_method define_singleton_method].freeze #: Array[String]
    EACH = %w[each each_with_index].freeze #: Array[String]
    VISIBILITY = %w[private public protected private_constant module_function].freeze #: Array[String]
    METHOD_OBJECTS = %w[method public_method instance_method public_instance_method singleton_method].freeze #: Array[String]
    MUTATORS = %w[<< push append prepend unshift pop shift delete delete_at delete_if
                  keep_if clear replace concat insert []= fill].freeze #: Array[String]
    # The same nodes Redefined counts as running code before a local is
    # read: any of them may rebind a parameter through binding or eval.
    RUNNERS = [
      Prism::CallNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::YieldNode, Prism::BlockNode, Prism::LambdaNode,
      Prism::CaseNode, Prism::CaseMatchNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode, Prism::RescueNode,
      Prism::RescueModifierNode, Prism::XStringNode, Prism::InterpolatedXStringNode, Prism::DefinedNode,
      Prism::PreExecutionNode, Prism::PostExecutionNode, Prism::FlipFlopNode, Prism::GlobalVariableWriteNode,
      Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode
    ].freeze #: Array[singleton(Prism::Node)]
    LOOPS = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode, Prism::RetryNode, Prism::RedoNode].freeze #: Array[singleton(Prism::Node)]
    PLAIN = [Prism::IntegerNode, Prism::NilNode, Prism::SymbolNode, Prism::StringNode].freeze #: Array[singleton(Prism::Node)]
    QUIET = [Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode].freeze #: Array[singleton(Prism::Node)]

    # One send whose name the texts close. names are the literals it may
    # call. on_self is true when the send has no receiver or self. owner is
    # the class or module it is written in ("::Crate"), nil at the top.
    # singleton is true when that self is the class.
    Site = Data.define(
      :path, #: String
      :line, #: Integer
      :names, #: Array[String]
      :on_self, #: bool
      :owner, #: String?
      :singleton #: bool
    )

    # One send the walk found, closed or not. node is the send itself, so
    # a parameter read can be held to the calls that run before it.
    Found = Data.define(
      :path, #: String
      :line, #: Integer
      :send_name, #: String
      :selector, #: Prism::Node?
      :receiver, #: Prism::Node?
      :on_self, #: bool
      :owner, #: String?
      :singleton, #: bool
      :scope, #: Scope
      :node #: Prism::CallNode
    )

    # A call the checker read, as Parameters records it. FiniteSends uses
    # it only to see whether a public method's call was reached.
    Seen = Data.define(
      :path, #: String
      :line, #: Integer
      :name, #: String
      :kind, #: String
      :receiver #: String?
    )

    # Where a send sits: the enclosing defs, outermost first, and whether
    # self is the class.
    Scope = Data.define(
      :owner, #: String?
      :singleton, #: bool
      :defs, #: Array[Def]
      :define_method_param, #: bool
      :each_bindings #: Hash[Symbol, Array[String]]
    )

    # A def the texts write, with its parameters and the calls of its name.
    # private is true when the texts make the method private. defaults
    # holds a keyword's default when that default is a symbol literal, and
    # nil when the default is anything else. body is the def's body, for
    # the rebind check. keyword_rest is true when the def takes `**`.
    Def = Data.define(
      :name, #: String
      :owner, #: String?
      :singleton, #: bool
      :path, #: String
      :line, #: Integer
      :parameters, #: Array[[String, String]]
      :writes, #: Set[Symbol]
      :define_method, #: bool
      :private, #: bool
      :defaults, #: Hash[String, String?]
      :body, #: Prism::Node?
      :keyword_rest #: bool
    )

    # path and line of each send the texts close, to the names it may call.
    # Two sends on one line share the union of their names, so a method
    # whose name is in neither stays closed.
    # @rbs texts: Hash[String, String]
    # @rbs seen: Array[Seen]
    #: (Hash[String, String], ?seen: Array[Seen]) -> Hash[[String, Integer], Array[String]]
    def self.closed(texts, seen: [])
      found = {} #: Hash[[String, Integer], Array[String]]
      sites(texts, seen: seen).each do |site|
        key = [site.path, site.line] #: [String, Integer]
        empty = [] #: Array[String]
        found[key] = (found.fetch(key, empty) | site.names).sort
      end
      found
    end

    # Every send the texts close, one site a send. seen is the checker's
    # calls: a public defining method closes only when each of its calls
    # is a call on self the checker reached.
    # @rbs texts: Hash[String, String]
    # @rbs seen: Array[Seen]
    #: (Hash[String, String], ?seen: Array[Seen]) -> Array[Site]
    def self.sites(texts, seen: [])
      Book.new(texts, seen).close
    end

    # Symbols and strings that only feed a closed send: the literals of a
    # table, or the literals a call passed for a settled parameter. They
    # name the methods the send calls, so they are not a second way in.
    # @rbs texts: Hash[String, String]
    # @rbs seen: Array[Seen]
    #: (Hash[String, String], ?seen: Array[Seen]) -> Array[[String, Integer, String]]
    def self.hushed(texts, seen: [])
      Book.new(texts, seen).hushed
    end

    # Why a send stayed open, for a test or a report. nil when it closed
    # or is not a computed send.
    # @rbs texts: Hash[String, String]
    # @rbs seen: Array[Seen]
    #: (Hash[String, String], ?seen: Array[Seen]) -> Hash[[String, Integer], String]
    def self.opened(texts, seen: [])
      Book.new(texts, seen).opened
    end

    # The walk of every text: constants, defs, calls, and sends.
    class Book
      #: (Hash[String, String], Array[Seen]) -> void
      def initialize(texts, seen)
        @texts = texts
        @seen = seen
        @trees = [] #: Array[[String, Prism::Node]]
        texts.each do |path, text|
          parsed = Prism.parse(text)
          @trees << [path, parsed.value] if parsed.success?
        end
        @constants = {} #: Hash[String, Array[Prism::Node]]
        @mutated_constants = Set.new #: Set[String]
        @defs = [] #: Array[Def]
        @calls = [] #: Array[[String, Prism::CallNode, Scope]]
        @sends = [] #: Array[Found]
        @define_method_names = Set.new #: Set[String]
        @symbols = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[[String, Integer]]]
        @hushed = [] #: Array[[String, Integer, String]]
        @private_names = Set.new #: Set[[String, String, bool]]
        @trees.each { |path, tree| collect(path, tree) }
        mark_private
      end

      #: () -> Array[Site]
      def close
        closed = {} #: Hash[Integer, Array[String]]
        opened = {} #: Hash[Integer, String]
        # Literal tables first: a parameter send may stand on a method
        # that a still-open send could call.
        @sends.each_with_index do |found, index|
          names, why = table_names(found)
          if names
            closed[index] = names
          elsif why
            opened[index] = why
          end
        end
        changed = true
        while changed
          changed = false
          @sends.each_with_index do |found, index|
            next if closed.key?(index)

            names, why = parameter_names(found, closed)
            if names
              closed[index] = names
              opened.delete(index)
              changed = true
            else
              opened[index] = why if why
            end
          end
        end
        found_open = {} #: Hash[[String, Integer], String]
        opened.each do |index, why|
          send = @sends.fetch(index)
          found_open[[send.path, send.line]] ||= why
        end
        @opened = found_open
        closed.each do |index, names|
          hush_closed(@sends.fetch(index), names)
        end
        closed.map do |index, names|
          send = @sends.fetch(index)
          Site.new(path: send.path, line: send.line, names: names, on_self: send.on_self,
                   owner: send.owner, singleton: send.singleton)
        end
      end

      #: () -> Array[[String, Integer, String]]
      def hushed
        close
        @hushed.uniq
      end

      #: () -> Hash[[String, Integer], String]
      def opened
        close unless defined?(@opened)
        @opened
      end

      private

      #: (String, Prism::Node) -> void
      def collect(path, tree)
        walk(tree, path, Scope.new(owner: nil, singleton: false, defs: [], define_method_param: false, each_bindings: {}))
      end

      #: (Prism::Node, String, Scope) -> void
      def walk(node, path, scope)
        case node
        when Prism::ClassNode, Prism::ModuleNode
          inner = [scope.owner&.delete_prefix("::"), node.constant_path.slice.delete_prefix("::")].compact.join("::")
          body = scope.with(owner: "::#{inner}", singleton: false, defs: [], define_method_param: false, each_bindings: {})
          walk_body(node, path, body)
          superclass = node.superclass if node.is_a?(Prism::ClassNode)
          walk(superclass, path, scope) if superclass
          return
        when Prism::SingletonClassNode
          walk_body(node, path, scope.with(singleton: true, defs: []))
          receiver = node.expression
          walk(receiver, path, scope) if receiver
          return
        when Prism::DefNode
          written = def_of(node, path, scope)
          @defs << written
          body = scope.with(singleton: written.singleton, defs: scope.defs + [written], define_method_param: false, each_bindings: {})
          walk(node.body, path, body) if node.body
          receiver = node.receiver
          walk(receiver, path, scope) if receiver
          return
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode
          empty_writes = [] #: Array[Prism::Node]
          writes = (@constants[node.name.to_s] ||= empty_writes)
          writes << node.value
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode
          if node.target.name
            empty_writes = [] #: Array[Prism::Node]
            writes = (@constants[node.target.name.to_s] ||= empty_writes)
            writes << node.value
          end
        when Prism::AssocNode
          value = node.value
          walk(value, path, scope) if value
          key = node.key
          walk(key, path, scope) unless key.is_a?(Prism::SymbolNode)
          return
        when Prism::CallNode
          note_call(node, path, scope)
          if VISIBILITY.include?(node.name.to_s) && node.receiver.nil?
            # `private :pack` names the method to change its visibility; it
            # does not call it.
            block = node.block
            walk(block, path, scope) if block
            return
          end
          walk_call(node, path, scope)
          return
        when Prism::SymbolNode
          found_symbols = @symbols[node.unescaped]
          found_symbols << [path, node.location.start_line]
        when Prism::StringNode
          found_symbols = @symbols[node.unescaped]
          found_symbols << [path, node.location.start_line]
        end
        node.compact_child_nodes.each { walk(_1, path, scope) }
      end

      #: (Prism::CallNode, String, Scope) -> void
      def walk_call(node, path, scope)
        receiver = node.receiver
        arguments = node.arguments
        walk(receiver, path, scope) if receiver
        walk(arguments, path, scope) if arguments
        block = node.block
        return unless block

        if node.name.to_s == "class_methods" && block.is_a?(Prism::BlockNode)
          walk_body(block, path, scope.with(singleton: true, defs: [], each_bindings: {}))
          return
        end

        if (definer = definer_of(node)) && block.is_a?(Prism::BlockNode)
          params = block_parameters(block)
          written = Def.new(name: literal_of(defined_name_of(node)).to_s, owner: scope.owner,
                            singleton: definer == "define_singleton_method",
                            path: path, line: node.location.start_line, parameters: params.map { [_1, "req"] },
                            writes: writes_in(block.body), define_method: true, private: false,
                            defaults: {}, body: block.body, keyword_rest: false)
          @defs << written
          inner = scope.with(defs: scope.defs + [written], define_method_param: true,
                             singleton: written.singleton, each_bindings: {})
          walk(block, path, inner)
          return
        end

        walk(block, path, each_scope(node, scope))
      end

      #: (Prism::BlockNode) -> Array[String]
      def block_parameters(block)
        params = block.parameters
        params = params.parameters if params.is_a?(Prism::BlockParametersNode)
        return [] unless params.is_a?(Prism::ParametersNode)

        params.requireds.filter_map { _1.name.to_s if _1.is_a?(Prism::RequiredParameterNode) }
      end

      #: (Prism::DefNode, String, Scope) -> Def
      def def_of(node, path, scope)
        singleton = !node.receiver.nil? || scope.singleton
        defaults = {} #: Hash[String, String?]
        node.parameters&.keywords&.each do |keyword|
          next unless keyword.is_a?(Prism::OptionalKeywordParameterNode)

          defaults[keyword.name.to_s] = symbol_of(keyword.value)
        end
        Def.new(name: node.name.to_s, owner: scope.owner, singleton: singleton, path: path,
                line: node.location.start_line, parameters: parameters_of(node.parameters),
                writes: writes_in(node.body), define_method: false, private: false,
                defaults: defaults, body: node.body,
                keyword_rest: !node.parameters&.keyword_rest.nil?)
      end

      #: (Prism::ParametersNode?) -> Array[[String, String]]
      def parameters_of(node)
        return [] unless node

        found = [] #: Array[[String, String]]
        node.requireds.each { found << [_1.name.to_s, "req"] if _1.is_a?(Prism::RequiredParameterNode) }
        node.optionals.each { found << [_1.name.to_s, "opt"] if _1.is_a?(Prism::OptionalParameterNode) }
        node.keywords.each do |keyword|
          next unless keyword.is_a?(Prism::RequiredKeywordParameterNode) || keyword.is_a?(Prism::OptionalKeywordParameterNode)

          found << [keyword.name.to_s, keyword.is_a?(Prism::RequiredKeywordParameterNode) ? "keyreq" : "key"]
        end
        rest = node.rest
        found << [rest.name.to_s, "rest"] if rest.is_a?(Prism::RestParameterNode) && rest.name
        found
      end

      # Walk a class, module, singleton class, or class_methods body in
      # order, so `private` with no argument marks the defs that follow.
      #: (Prism::ClassNode | Prism::ModuleNode | Prism::SingletonClassNode | Prism::BlockNode, String, Scope) -> void
      def walk_body(node, path, scope)
        body = node.body
        empty = [] #: Array[Prism::Node]
        statements = body.is_a?(Prism::StatementsNode) ? body.body : (body ? [body] : empty)
        section = "public"
        statements.each do |statement|
          if statement.is_a?(Prism::CallNode) && statement.receiver.nil? && %w[private public protected].include?(statement.name.to_s) &&
             (statement.arguments.nil? || statement.arguments.arguments.empty?)
            section = statement.name.to_s
            next
          end
          if statement.is_a?(Prism::DefNode)
            written = def_of(statement, path, scope).with(private: section == "private")
            @defs << written
            inner = scope.with(singleton: written.singleton, defs: scope.defs + [written], define_method_param: false, each_bindings: {})
            walk(statement.body, path, inner) if statement.body
            receiver = statement.receiver
            walk(receiver, path, scope) if receiver
            next
          end

          walk(statement, path, scope)
        end
      end

      #: () -> void
      def mark_private
        @calls.each do |_path, node, scope|
          next unless node.receiver.nil? && %w[private private_class_method].include?(node.name.to_s)

          singleton = node.name.to_s == "private_class_method" || scope.singleton
          (node.arguments&.arguments || []).each do |argument|
            name = literal_of(argument)
            @private_names << [scope.owner.to_s, name, singleton] if name
          end
        end
        @defs.map! do |written|
          next written if written.private || written.define_method

          written.with(private: @private_names.include?([written.owner.to_s, written.name, written.singleton]))
        end
      end

      #: (Prism::Node?) -> Set[Symbol]
      def writes_in(node)
        found = Set.new #: Set[Symbol]
        return found unless node

        nodes = [node] #: Array[Prism::Node]
        nodes.each do |each|
          nodes.concat(each.compact_child_nodes)
          found << each.name if each.is_a?(Prism::LocalVariableWriteNode) || each.is_a?(Prism::LocalVariableOrWriteNode) ||
                                each.is_a?(Prism::LocalVariableOperatorWriteNode) || each.is_a?(Prism::LocalVariableTargetNode)
        end
        found
      end

      #: (Prism::CallNode, String, Scope) -> void
      def note_call(node, path, scope)
        @calls << [path, node, scope]
        if definer_of(node)
          literal = literal_of(defined_name_of(node))
          @define_method_names << literal if literal
        end
        if node.receiver.is_a?(Prism::ConstantReadNode) && MUTATORS.include?(node.name.to_s)
          @mutated_constants << node.receiver.name.to_s
        end
        return unless SENDS.include?(node.name.to_s)

        selector = node.arguments&.arguments&.first
        return if selector.nil? || literal_of(selector)

        on_self = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
        @sends << Found.new(path: path, line: node.location.start_line, send_name: node.name.to_s,
                            selector: selector, receiver: node.receiver, on_self: on_self,
                            owner: scope.owner, singleton: scope.singleton, scope: scope, node: node)
      end

      #: (Prism::CallNode, Scope) -> Scope
      def each_scope(node, scope)
        return scope unless EACH.include?(node.name.to_s) && node.block.is_a?(Prism::BlockNode)

        names = table_of(node.receiver, scope)
        return scope unless names

        block = node.block
        params = block.parameters
        params = params.parameters if params.is_a?(Prism::BlockParametersNode)
        return scope unless params.is_a?(Prism::ParametersNode)

        first = params.requireds.first
        return scope unless first.is_a?(Prism::RequiredParameterNode)

        bound = scope.each_bindings.merge(first.name => names)
        if node.name.to_s == "each_with_index" && params.requireds[1].is_a?(Prism::RequiredParameterNode)
          bound = bound.dup
        end
        scope.with(each_bindings: bound)
      end

      #: (Found) -> [Array[String]?, String?]
      def table_names(found)
        selector = found.selector
        return [nil, "the send name is not a value the texts settle"] unless selector

        if define_method_around?(found)
          return [nil, "define_method around the send"]
        end

        names = names_of(selector, found.scope)
        return [names.uniq.sort, nil] if names && !names.empty?

        [nil, "the send name is not a literal array, a frozen constant, an interpolation over such a set, or a parameter every call settles"]
      end

      #: (Prism::Node, Scope) -> Array[String]?
      def names_of(node, scope)
        case node
        when Prism::LocalVariableReadNode
          scope.each_bindings[node.name]
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode
          interpolated(node, scope)
        when Prism::ParenthesesNode
          body = node.body
          body.is_a?(Prism::StatementsNode) && body.body.one? ? names_of(body.body.first, scope) : nil
        end
      end

      #: (Prism::InterpolatedStringNode | Prism::InterpolatedSymbolNode, Scope) -> Array[String]?
      def interpolated(node, scope)
        prefix = +""
        suffix = +""
        names = nil #: Array[String]?
        seen = false
        node.parts.each do |part|
          if part.is_a?(Prism::StringNode)
            if seen
              suffix << part.unescaped
            else
              prefix << part.unescaped
            end
          elsif part.is_a?(Prism::EmbeddedStatementsNode) && !seen
            body = part.statements
            return nil unless body.is_a?(Prism::StatementsNode) && body.body.one?

            names = names_of(body.body.first, scope)
            return nil unless names

            seen = true
          else
            return nil
          end
        end
        return nil unless names

        names.map { "#{prefix}#{_1}#{suffix}" }
      end

      #: (Prism::Node?, Scope) -> Array[String]?
      def table_of(node, scope)
        case node
        when Prism::ArrayNode
          literals = node.elements.map { literal_of(_1) }
          literals.all? ? literals.compact : nil
        when Prism::ConstantReadNode
          frozen_constant(node.name.to_s)
        when Prism::CallNode
          node.name == :freeze && !node.arguments ? table_of(node.receiver, scope) : nil
        when Prism::LocalVariableReadNode
          # A local that holds an array may have been mutated after the write.
          nil
        end
      end

      #: (String) -> Array[String]?
      def frozen_constant(name)
        empty_writes = [] #: Array[Prism::Node]
        writes = @constants.fetch(name, empty_writes)
        return nil unless writes.one?
        return nil if @mutated_constants.include?(name)

        value = writes.first
        return nil unless value.is_a?(Prism::CallNode) && value.name == :freeze && !value.arguments && !value.block

        table_of(value.receiver, Scope.new(owner: nil, singleton: false, defs: [], define_method_param: false, each_bindings: {}))
      end

      #: (Found, Hash[Integer, Array[String]]) -> [Array[String]?, String?]
      def parameter_names(found, closed)
        selector = found.selector
        return [nil, nil] unless selector.is_a?(Prism::LocalVariableReadNode)

        if define_method_around?(found)
          return [nil, "define_method around the send"]
        end

        written = found.scope.defs.reverse.find { |each| each.parameters.any? { _1[0] == selector.name.to_s } }
        return [nil, "the send name is not a parameter of the method that defines the send"] unless written

        method = @defs.find { |each| each.path == written.path && each.line == written.line && each.name == written.name } || written
        return [nil, "the parameter is written again in the method"] if method.writes.include?(selector.name)
        return [nil, "define_method around the send"] if method.define_method
        return [nil, "the def takes a keyword rest or forwards keywords"] if method.keyword_rest
        if (rebind = rebound?(method, found))
          return [nil, rebind]
        end

        names, why = literals_passed(method, selector.name.to_s)
        return [nil, why] unless names

        if (unseen = unseen_calls(method))
          return [nil, unseen]
        end

        if (receiver_why = receiver_unsettled(found, closed))
          return [nil, receiver_why]
        end

        if (reach = reachable_otherwise(method, found, closed))
          return [nil, reach]
        end

        [names.uniq.sort, nil]
      end

      #: (Def, String) -> [Array[String]?, String?]
      def literals_passed(method, parameter)
        calls = calls_of(method)
        return [nil, "no call of #{method.name} is in the checked files, so the set cannot be closed"] if calls.empty?

        keyword = keyword_parameter?(method, parameter)
        names = [] #: Array[String]
        calls.each do |path, node, _scope|
          if forwarded?(node)
            return [nil, "a call of #{method.name} at #{path}:#{node.location.start_line} forwards keywords, so the set cannot be closed"]
          end

          literal = argument_literal(node, method, parameter)
          unless literal
            wanted = keyword ? "a symbol literal" : "a symbol or string literal"
            return [nil, "a call of #{method.name} at #{path}:#{node.location.start_line} does not pass #{wanted} for #{parameter}"]
          end

          names << literal
        end
        [names, nil]
      end

      #: (Def, String) -> bool
      def keyword_parameter?(method, parameter)
        kind = method.parameters.find { _1[0] == parameter }&.last
        %w[keyreq key].include?(kind)
      end

      #: (Prism::CallNode) -> bool
      def forwarded?(node)
        return true if node.arguments&.arguments&.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        hash = node.arguments&.arguments&.find { _1.is_a?(Prism::KeywordHashNode) }
        hash.is_a?(Prism::KeywordHashNode) && hash.elements.any? { _1.is_a?(Prism::AssocSplatNode) }
      end

      #: (Def) -> Array[[String, Prism::CallNode, Scope]]
      def calls_of(method)
        @calls.select do |_path, node, _scope|
          node.name.to_s == method.name && !SENDS.include?(node.name.to_s)
        end
      end

      #: (Prism::CallNode, Def, String) -> String?
      def argument_literal(node, method, parameter)
        return nil if node.arguments&.arguments&.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        kind = method.parameters.find { _1[0] == parameter }&.last
        if %w[keyreq key].include?(kind)
          hash = node.arguments&.arguments&.find { _1.is_a?(Prism::KeywordHashNode) }
          if hash.nil?
            return method.defaults[parameter] if kind == "key"
            return nil
          end
          return nil unless hash.is_a?(Prism::KeywordHashNode)
          return nil if hash.elements.any? { _1.is_a?(Prism::AssocSplatNode) }

          pair = hash.elements.find { _1.is_a?(Prism::AssocNode) && literal_of(_1.key) == parameter }
          return symbol_of(pair.value) if pair.is_a?(Prism::AssocNode)
          return method.defaults[parameter] if kind == "key"
          return nil
        end

        positional = method.parameters.select { %w[req opt].include?(_1[1]) }
        index = positional.index { _1[0] == parameter }
        return nil unless index

        given = (node.arguments&.arguments || []).reject { _1.is_a?(Prism::KeywordHashNode) }
        literal_of(given[index])
      end

      #: (Found, Hash[Integer, Array[String]]) -> String?
      def receiver_unsettled(found, closed)
        receiver = found.receiver
        return nil unless receiver.is_a?(Prism::CallNode) && SENDS.include?(receiver.name.to_s)

        selector = receiver.arguments&.arguments&.first
        return nil if selector && literal_of(selector)

        index = @sends.index do |other|
          other.path == found.path && other.selector.equal?(selector) &&
            other.line == receiver.location.start_line
        end
        return "the receiver send's name is also a parameter and is not settled the same way" unless index && closed.key?(index)

        nil
      end

      #: (Def, Found, Hash[Integer, Array[String]]) -> String?
      def reachable_otherwise(method, found, closed)
        if @define_method_names.include?(method.name)
          return "#{method.name} is defined by define_method, so a call the texts do not show may pass another name"
        end

        empty_named = [] #: Array[[String, Integer]]
        named = @symbols.fetch(method.name, empty_named)
        named = named.reject do |path, line|
          calls_of(method).any? { |call_path, node, _| call_path == path && node.location.start_line == line } ||
            visibility_name?(path, line, method.name)
        end
        unless named.empty?
          path, line = named.first
          return "#{method.name} is named at #{path}:#{line}, and something may call it by that name"
        end

        objects = @calls.find do |_path, node, _scope|
          METHOD_OBJECTS.include?(node.name.to_s) && literal_of(node.arguments&.arguments&.first) == method.name
        end
        if objects
          path, node, = objects
          return "#{method.name} is named at #{path}:#{node.location.start_line} by #{node.name}, and something may call it by that name"
        end

        @sends.each_with_index do |other, index|
          next if other.path == found.path && other.line == found.line
          next if closed.key?(index)
          next unless may_reach?(other, method)

          return "a call of #{other.send_name} at #{other.path}:#{other.line} may reach #{method.name}, so the set cannot be closed"
        end
        nil
      end

      #: (Found, Def) -> bool
      def may_reach?(send, method)
        if method.singleton
          return class_receiver?(send)
        end

        # public_send reaches public methods; send and __send__ reach private
        # ones too. Visibility is not in this walk, so any of them may reach
        # an instance method.
        true
      end

      #: (Found, Array[String]) -> void
      def hush_closed(found, names)
        selector = found.selector
        if selector.is_a?(Prism::LocalVariableReadNode) && (bound = found.scope.each_bindings[selector.name])
          bound.each { |name| @hushed << [found.path, found.line, name] }
        end
        names.each { |name| @hushed << [found.path, found.line, name] }
        return unless selector.is_a?(Prism::LocalVariableReadNode)

        written = found.scope.defs.reverse.find { |each| each.parameters.any? { _1[0] == selector.name.to_s } }
        return unless written

        method = @defs.find { |each| each.path == written.path && each.line == written.line && each.name == written.name } || written
        calls_of(method).each do |path, node, _scope|
          literal = argument_literal(node, method, selector.name.to_s)
          @hushed << [path, node.location.start_line, literal] if literal
        end
      end

      # A send written in a define_method block stays open, whether its
      # name is the block's own parameter or a parameter of the enclosing
      # method. The block runs later, on a class the texts may not name.
      #: (Found) -> bool
      def define_method_around?(found)
        found.scope.define_method_param || found.scope.defs.any?(&:define_method)
      end

      # define_method, or a send of that name. The block still runs later.
      #: (Prism::CallNode) -> String?
      def definer_of(node)
        return node.name.to_s if DEFINERS.include?(node.name.to_s)
        return nil unless SENDS.include?(node.name.to_s)

        name = literal_of(node.arguments&.arguments&.first)
        DEFINERS.include?(name) ? name : nil
      end

      #: (Prism::CallNode) -> Prism::Node?
      def defined_name_of(node)
        arguments = node.arguments&.arguments || []
        SENDS.include?(node.name.to_s) ? arguments[1] : arguments[0]
      end

      #: (Found) -> bool
      def class_receiver?(send)
        return send.singleton if send.on_self

        receiver = send.receiver
        return true if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
        return true if receiver.nil?

        false
      end

      #: (Prism::Node?) -> String?
      def literal_of(node)
        return node.unescaped if node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)

        nil
      end

      #: (Prism::Node?) -> String?
      def symbol_of(node)
        node.unescaped if node.is_a?(Prism::SymbolNode)
      end

      #: (String, Integer, String) -> bool
      def visibility_name?(path, line, name)
        @calls.any? do |call_path, node, _scope|
          call_path == path && node.location.start_line == line && VISIBILITY.include?(node.name.to_s) &&
            (node.arguments&.arguments || []).any? { literal_of(_1) == name }
        end
      end

      # Parameters' rule: a private method is reached through self alone,
      # and a public method only through a call on self the checker
      # reached. A symbol or string of the name, a send with a non-literal
      # name, or method(:name) is an unseen call.
      #: (Def) -> String?
      def unseen_calls(method)
        calls = calls_of(method)
        if method.private
          return nil
        end

        calls.each do |path, node, _scope|
          unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
            return "#{method.name} is public and the call at #{path}:#{node.location.start_line} is not on self, so a call the texts do not show may pass another name"
          end

          reached = @seen.find { |call| call.path == path && call.line == node.location.start_line && call.name == method.name }
          unless reached && reached.kind == "typed" && (reached.receiver.nil? || reached.receiver == "self")
            return "#{method.name} is public and the call at #{path}:#{node.location.start_line} is not a call on self the checker reached"
          end
        end
        nil
      end

      # Redefined's literal-local rule: a parameter stays the value the
      # call passed only when nothing writes it and no node that runs
      # code stands before the read.
      #: (Def, Found) -> String?
      def rebound?(method, found)
        selector = found.selector
        return nil unless selector.is_a?(Prism::LocalVariableReadNode)

        body = method.body
        return "the def may rebind #{selector.name}" unless body
        return "binding or eval in the def may rebind #{selector.name}" if opens_binding?(body)
        return "a block in the def writes #{selector.name}" if block_writes?(body, selector.name)

        guard = guard_of(body)
        return nil if unexposed?(selector, guard, found.node)

        "a call or other code in the def runs before #{selector.name} is read, so the parameter may be rebound"
      end

      #: (Prism::Node) -> bool
      def opens_binding?(body)
        nodes = [body] #: Array[Prism::Node]
        nodes.each do |each|
          nodes.concat(each.compact_child_nodes)
          return true if each.is_a?(Prism::CallNode) && %w[binding eval].include?(each.name.to_s)
        end
        false
      end

      #: (Prism::Node, Symbol) -> bool
      def block_writes?(body, name)
        nodes = [body] #: Array[Prism::Node]
        nodes.each do |each|
          if each.is_a?(Prism::BlockNode) || each.is_a?(Prism::LambdaNode)
            return true if writes_in(each).include?(name)
          end
          nodes.concat(each.compact_child_nodes)
        end
        false
      end

      #: (Prism::Node) -> [Array[Prism::Node], Array[[Integer, Integer]], bool]
      def guard_of(body)
        top = body.is_a?(Prism::StatementsNode) ? body.body : [body] #: Array[Prism::Node]
        found = [] #: Array[Prism::Node]
        quiet = Set.new #: Set[Integer]
        loops = false
        nodes = [body] #: Array[Prism::Node]
        nodes.each do |each|
          next if each.is_a?(Prism::DefNode)

          if each.is_a?(Prism::StatementsNode)
            each.body[0...-1]&.each { |statement| quiet << statement.object_id if quiet?(statement) }
          end
          loops = true if LOOPS.any? { each.is_a?(_1) }
          found << each if runs?(each) && !quiet.include?(each.object_id)
          nodes.concat(each.compact_child_nodes)
        end
        [found, top.map { [_1.location.start_offset, _1.location.end_offset] }, loops]
      end

      #: (Prism::Node) -> bool
      def quiet?(node)
        return false unless node.is_a?(Prism::CallNode) && node.block.nil?

        (node.arguments&.arguments || []).all? { |argument| QUIET.any? { argument.is_a?(_1) } }
      end

      #: (Prism::Node) -> bool
      def runs?(node)
        case node
        when Prism::RangeNode then ![node.left, node.right].compact.all? { |end_| PLAIN.any? { end_.is_a?(_1) } }
        when Prism::HashNode, Prism::KeywordHashNode
          node.elements.any? { |element| !element.is_a?(Prism::AssocNode) || PLAIN.none? { element.key.is_a?(_1) } }
        else
          RUNNERS.any? { node.is_a?(_1) } || node.class.name.to_s.end_with?("OperatorWriteNode")
        end
      end

      #: (Prism::Node, [Array[Prism::Node], Array[[Integer, Integer]], bool], Prism::CallNode) -> bool
      def unexposed?(read, guard, call)
        exposures, statements, loops = guard
        return false if loops

        line = statement(read, statements)
        exposures.all? do |each|
          next true if each.equal?(call)
          # A parent call runs after its receiver, so it does not stand
          # before a read inside that receiver.
          next true if call.location.start_offset >= each.location.start_offset && call.location.end_offset <= each.location.end_offset
          next true if line && (later = statement(each, statements)) && later > line
          inside = each.location.start_offset >= call.location.start_offset && each.location.end_offset <= call.location.end_offset
          inside && each.location.start_offset >= read.location.end_offset
        end
      end

      #: (Prism::Node, Array[[Integer, Integer]]) -> Integer?
      def statement(node, statements)
        offset = node.location.start_offset
        statements.index { |first, last| offset >= first && offset < last }
      end
    end
  end
end
