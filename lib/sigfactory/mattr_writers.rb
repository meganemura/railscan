# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Pure: the checked texts in; the writers Active Support's
  # `mattr_writer` and `mattr_accessor` define, out. Those writers have no
  # def the checker reads: the macro builds the def as a string and runs
  # it with `module_eval`. The generated writer stores its argument and
  # returns that argument.
  #
  # A writer is listed only when every call that can define it is a
  # literal macro in the class or module body, and nothing in the texts
  # defines the writer again. A computed name, a replaced macro, a
  # `thread_mattr` writer, and a writer the texts define stay out.
  module MattrWriters
    MACROS = %i[mattr_writer mattr_accessor cattr_writer cattr_accessor].freeze #: Array[Symbol]
    READERS = %i[mattr_reader cattr_reader].freeze #: Array[Symbol]
    THREAD = %i[thread_mattr_writer thread_mattr_accessor thread_cattr_writer thread_cattr_accessor thread_mattr_reader thread_cattr_reader].freeze #: Array[Symbol]
    DEFINERS = (MACROS + READERS + THREAD).freeze #: Array[Symbol]
    NAME = /\A[_A-Za-z]\w*\z/ #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[[String, String, bool]]
    def self.decide(texts)
      return Set.new if texts.each_value.any? { replaced_macro?(_1) }

      found = Set.new #: Set[[String, String, bool]]
      refused = Set.new #: Set[String]
      texts.each_value do |text|
        walk(text, found, refused)
      end
      found.reject { |owner, name, _singleton| refused.include?(owner) || redefined?(texts, owner, name) }.to_set
    end

    # @rbs text: String
    #: (String) -> bool
    def self.replaced_macro?(text)
      return false unless DEFINERS.any? { text.include?(_1.to_s) }

      found = false
      visit(Prism.parse(text).value) do |node|
        next unless node.is_a?(Prism::DefNode) && DEFINERS.include?(node.name)

        found = true
      end
      found
    end

    # @rbs texts: Hash[String, String]
    # @rbs owner: String
    # @rbs name: String
    #: (Hash[String, String], String, String) -> bool
    def self.redefined?(texts, owner, name)
      short = owner.split("::").last
      texts.each_value.any? do |text|
        next false unless text.include?(name) || text.include?(short.to_s)

        hit = false
        visit(Prism.parse(text).value) do |node|
          hit = true if defines?(node, name)
        end
        hit
      end
    end

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.defines?(node, name)
      return true if node.is_a?(Prism::DefNode) && node.name.to_s == name
      return false unless node.is_a?(Prism::CallNode)

      if %i[define_method define_singleton_method alias_method].include?(node.name)
        return literal_name(node.arguments&.arguments&.first) == name
      end
      if %i[alias].include?(node.name)
        return literal_name(node.arguments&.arguments&.first) == name
      end

      false
    end

    # @rbs text: String
    # @rbs found: Set[[String, String, bool]]
    # @rbs refused: Set[String]
    #: (String, Set[[String, String, bool]], Set[String]) -> void
    def self.walk(text, found, refused)
      return unless DEFINERS.any? { text.include?(_1.to_s) } || text.include?("send")

      visit_scoped(Prism.parse(text).value, nil) do |node, owner|
        next unless node.is_a?(Prism::CallNode)

        if THREAD.include?(node.name) && owner
          refused << owner
          next
        end
        next unless MACROS.include?(node.name) || send_of_macro?(node)

        # A send on another object does not define this class's writer.
        unless owner && MACROS.include?(node.name) && own_receiver?(node)
          refused << owner if owner && reaches_owner?(node, owner)
          next
        end

        names, instance = listed(node)
        if names.nil?
          refused << owner
          next
        end
        names.each do |bare|
          found << [owner, "#{bare}=", true]
          found << [owner, "#{bare}=", false] if instance
        end
      end
      refused << "*" if refused.include?("*")
      found.reject! { refused.include?("*") } if refused.include?("*")
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.send_of_macro?(node)
      return false unless %i[send public_send __send__].include?(node.name)

      first = literal_name(node.arguments&.arguments&.first)
      first.nil? || DEFINERS.map(&:to_s).include?(first)
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.own_receiver?(node)
      receiver = node.receiver
      receiver.nil? || receiver.is_a?(Prism::SelfNode)
    end

    # A send that can define a writer on this class: on the class, on
    # self, or on a receiver the text does not name.
    # @rbs node: Prism::CallNode
    # @rbs owner: String
    #: (Prism::CallNode, String) -> bool
    def self.reaches_owner?(node, owner)
      return true if own_receiver?(node)

      receiver = node.receiver
      return true unless receiver

      named = constant_name(receiver, nil)
      named.nil? || named == owner || owner.end_with?(named)
    end

    # The literal names a macro call defines, and whether it also defines
    # the instance writer. nil when the call does not settle that.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> [Array[String]?, bool]
    def self.listed(node)
      arguments = node.arguments&.arguments || []
      # A block is the default value. It does not change the writer.
      return [nil, false] if arguments.empty?

      last = arguments.last
      options = last.is_a?(Prism::KeywordHashNode) ? last : nil
      listed = options ? arguments.first(arguments.size - 1) : arguments
      names = listed.filter_map { literal_name(_1) }
      return [nil, false] if names.size != listed.size || names.empty? || names.any? { !_1.match?(NAME) }

      instance = MACROS.include?(node.name)
      if options
        options.elements.each do |pair|
          return [nil, false] unless pair.is_a?(Prism::AssocNode)

          key = literal_name(pair.key)
          return [nil, false] if key.nil?
          next if key == "default"

          unless %w[instance_writer instance_accessor instance_reader].include?(key)
            return [nil, false]
          end
          flag = pair.value
          return [nil, false] unless flag.is_a?(Prism::TrueNode) || flag.is_a?(Prism::FalseNode)
          instance = false if %w[instance_writer instance_accessor].include?(key) && flag.is_a?(Prism::FalseNode)
        end
      end
      [names, instance]
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def self.literal_name(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then node.unescaped
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) { (Prism::Node) -> void } -> void
    def self.visit(node, &block)
      return unless node

      block.call(node)
      node.compact_child_nodes.each { visit(_1, &block) }
    end

    # @rbs node: Prism::Node?
    # @rbs owner: String?
    #: (Prism::Node?, String?) { (Prism::Node, String?) -> void } -> void
    def self.visit_scoped(node, owner, &block)
      return unless node

      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        owner = constant_name(node.constant_path, owner)
      end
      block.call(node, owner)
      node.compact_child_nodes.each { visit_scoped(_1, owner, &block) }
    end

    # @rbs node: Prism::Node
    # @rbs outer: String?
    #: (Prism::Node?, String?) -> String?
    def self.constant_name(node, outer)
      case node
      when Prism::ConstantReadNode
        outer ? "#{outer}::#{node.name}" : "::#{node.name}"
      when Prism::ConstantPathNode
        parent = node.parent ? constant_name(node.parent, outer) : nil
        name = node.name
        return nil unless name

        parent ? "#{parent}::#{name}" : "::#{name}"
      end
    end
  end
end
