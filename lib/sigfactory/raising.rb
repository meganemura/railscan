# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: the checked texts in, the declarations of Kernel whose bot still
  # says the call never returns out. The core signature of Kernel#raise,
  # exit, abort, and throw is a premise about Ruby's own methods: a text
  # that reopens Kernel, prepends a module, or extends one object with a
  # def of the name puts a method that returns in front of the core one,
  # while the checker still reaches the core declaration. So a name stays
  # only where no text defines a method of that name anywhere: a def, a
  # literal define_method, define_singleton_method, alias_method, or alias.
  # A text that defines a name it does not write out (define_method with a
  # computed name, or a string run as Ruby) may define any of them, so it
  # keeps none. It knows Prism and nothing of Steep, files, or Rails.
  module Raising
    # The methods whose bot says the call never returns: Kernel#raise and
    # its alias fail raise in every case, exit and abort raise SystemExit,
    # exit! ends the process, and throw jumps to its catch or raises
    # UncaughtThrowError, so nothing after one runs and it gives no value.
    # Other bot calls, such as loop, can end and give one.
    NAMES = %w[raise fail exit exit! abort throw].freeze #: Array[String]

    # Calls that define the method their first argument names.
    DEFINERS = %i[define_method define_singleton_method alias_method].freeze #: Array[Symbol]

    # Calls that run a string as Ruby, which may hold a def of any name.
    EVALS = %i[class_eval module_eval instance_eval eval].freeze #: Array[Symbol]

    # Kernel declares each name as a module function, so a call on Kernel
    # itself reaches the same body: both declarations count.
    # @rbs names: Array[String]
    #: (Array[String]) -> Array[String]
    def self.declarations(names) = names.flat_map { ["::Kernel##{_1}", "::Kernel.#{_1}"] }

    # The declarations whose bot the checked texts leave standing.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Array[String]
    def self.kept(texts)
      defined = [] #: Array[String]
      texts.each do |text|
        found = defined_names(Prism.parse(text).value)
        return [] unless found

        defined.concat(found)
      end
      declarations(NAMES - defined)
    end

    # The names a tree defines, or nil when it may define one it does not
    # write out.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]?
    def self.defined_names(node)
      names = [] #: Array[String]
      stack = [node] #: Array[Prism::Node]
      until stack.empty?
        current = stack.pop or break
        case current
        when Prism::DefNode
          names << current.name.to_s
        when Prism::AliasMethodNode
          name = current.new_name
          return nil unless name.is_a?(Prism::SymbolNode)

          names << name.unescaped
        when Prism::CallNode
          if DEFINERS.include?(current.name)
            first = current.arguments&.arguments&.first
            return nil unless first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)

            names << first.unescaped
          elsif EVALS.include?(current.name) && current.arguments
            return nil
          end
        end
        stack.concat(current.compact_child_nodes)
      end
      names
    end
  end
end
