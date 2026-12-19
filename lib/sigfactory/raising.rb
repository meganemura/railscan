# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # Pure: the checked texts in, the declarations of Kernel whose bot still
  # says the call never returns out. The core signature of Kernel#raise,
  # exit, abort, and throw is a premise about Ruby's own methods: a text
  # that reopens Kernel, prepends a module, or extends one object with a
  # method of the name puts a method that returns in front of the core one,
  # while the checker still reaches the core declaration. A name stays only
  # where no text writes it: as a def, an alias, or a symbol or string
  # literal anywhere, since every way Ruby and the libraries define a method
  # from code (define_method, attr_reader, Struct.new, Forwardable's
  # def_delegator, Active Support's delegate, send of any of these, undef)
  # takes the name as such a literal. A text that may define a name it does
  # not write out keeps none: a symbol built at run time, a definer, a send
  # of one, Struct.new, or Data.define given a computed name, a send whose
  # name is computed and that passes something other than a literal, or a
  # string run as Ruby. It knows Prism and nothing of Steep, files, or Rails.
  module Raising
    # The methods whose bot says the call never returns: Kernel#raise and
    # its alias fail raise in every case, exit and abort raise SystemExit,
    # exit! ends the process, and throw jumps to its catch or raises
    # UncaughtThrowError, so nothing after one runs and it gives no value.
    # Other bot calls, such as loop, can end and give one.
    NAMES = %w[raise fail exit exit! abort throw].freeze #: Array[String]

    # Calls that define methods named by their arguments.
    DEFINERS = %i[define_method define_singleton_method alias_method attr attr_reader attr_writer attr_accessor
                  def_delegator def_delegators def_instance_delegator def_instance_delegators
                  def_single_delegator def_single_delegators instance_delegate single_delegate delegate
                  remove_method undef_method attribute alias_attribute enum store_accessor scope
                  class_attribute cattr_reader cattr_writer cattr_accessor mattr_reader mattr_writer mattr_accessor
                  thread_mattr_reader thread_mattr_writer thread_mattr_accessor delegate_missing_to
                  has_many has_one belongs_to has_and_belongs_to_many].freeze #: Array[Symbol]

    # The options of the macros that change the names they define.
    NAMING_OPTIONS = %w[prefix suffix _prefix _suffix].freeze #: Array[String]

    # The calls that make a class with a reader per member they are given.
    MEMBER_CLASSES = [%i[Struct new], %i[Data define]].freeze #: Array[[Symbol, Symbol]]

    # Calls that run their first argument as a method name.
    SENDS = %i[send public_send __send__].freeze #: Array[Symbol]

    # Calls that run a string as Ruby, which may hold a def of any name.
    EVALS = %i[class_eval module_eval instance_eval eval].freeze #: Array[Symbol]

    # The arguments a definer or a computed send may pass and still name no
    # method the text does not write out.
    SETTLED = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode,
               Prism::TrueNode, Prism::FalseNode].freeze #: Array[singleton(Prism::Node)]

    # Kernel declares each name as a module function, so a call on Kernel
    # itself reaches the same body: both declarations count.
    # @rbs names: Array[String]
    #: (Array[String]) -> Array[String]
    def self.declarations(names) = names.flat_map { ["::Kernel##{_1}", "::Kernel.#{_1}"] }

    # The declarations whose bot the checked texts leave standing.
    # @rbs texts: Array[String]
    #: (Array[String]) -> Array[String]
    def self.kept(texts)
      written = [] #: Array[String]
      texts.each do |text|
        found = written_names(Prism.parse(text).value)
        return [] unless found

        written.concat(found)
      end
      declarations(NAMES - written)
    end

    # The names a tree writes as a def, an alias, or a literal, or nil when
    # it may define one it does not write out.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]?
    def self.written_names(node)
      names = [] #: Array[String]
      stack = [node] #: Array[Prism::Node]
      until stack.empty?
        current = stack.pop or break
        case current
        when Prism::DefNode
          names << current.name.to_s
        when Prism::SymbolNode, Prism::StringNode
          names << current.unescaped
        when Prism::InterpolatedSymbolNode
          # A symbol built at run time can name any method wherever a
          # definer takes it, as `Struct.new(:"exit")` does.
          return nil
        when Prism::CallNode
          return nil unless settled_call?(current)
        end
        stack.concat(current.compact_child_nodes)
      end
      names
    end

    # Whether a call defines only names it writes out.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.settled_call?(call)
      arguments = call.arguments&.arguments || []
      return arguments.empty? if EVALS.include?(call.name)
      return arguments.all? { settled_argument?(_1) } if DEFINERS.include?(call.name) || member_class?(call)
      return true unless SENDS.include?(call.name)

      first, *rest = arguments
      return true if first.nil?
      return rest.all? { settled_argument?(_1) } if !first.is_a?(Prism::SymbolNode) && !first.is_a?(Prism::StringNode)

      sent = first.unescaped.to_sym
      return rest.empty? if EVALS.include?(sent)

      !DEFINERS.include?(sent) || rest.all? { settled_argument?(_1) }
    end

    # Whether a hash key is an option that changes the names a macro defines.
    # @rbs key: Prism::Node
    #: (Prism::Node) -> bool
    def self.naming?(key) = key.is_a?(Prism::SymbolNode) && NAMING_OPTIONS.include?(key.unescaped)

    # Whether a call makes a class with a reader per argument, as
    # Struct.new and Data.define do.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.member_class?(call)
      receiver = call.receiver
      name = case receiver
             when Prism::ConstantReadNode then receiver.name
             when Prism::ConstantPathNode then receiver.name
             end
      MEMBER_CLASSES.include?([name, call.name])
    end

    # Whether an argument names nothing the text does not write out: a
    # literal, an array of literals, a lambda, or a hash whose keys are
    # literals: the value of an option such as `default:` or `to:` defines no
    # name, but delegate's `prefix:` and enum's `_suffix:` change the names
    # they define, so a computed value of one counts.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.settled_argument?(node)
      return true if SETTLED.any? { node.is_a?(_1) }

      case node
      when Prism::ArrayNode then node.elements.all? { settled_argument?(_1) }
      when Prism::KeywordHashNode, Prism::HashNode
        node.elements.all? { |element| element.is_a?(Prism::AssocNode) && settled_argument?(element.key) && (!naming?(element.key) || settled_argument?(element.value)) }
      when Prism::BlockArgumentNode, Prism::LambdaNode then true
      else false
      end
    end
  end
end
