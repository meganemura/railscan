# frozen_string_literal: true
# rbs_inline: enabled

require_relative "facts"

module Railscan
  # Where the app's own signature files say something the booted app
  # denies. What those files declare wins over what railscan writes, so
  # Steep checks every caller against it, and Steep compares a signature
  # with a def in the checked source only, by its arity. Pure: what the
  # signatures claim and what the app answers in, the findings out. It
  # knows neither RBS's parser nor Rails. Exact or silent: where the app
  # cannot say, it reports nothing.
  module FalseSignatures
    # Where a claim is written: a signature file by its path from the app
    # root, and the line and the column, from 0, where the claim starts.
    Place = Data.define(
      :path, #: String
      :line, #: Integer
      :column #: Integer
    )

    # The calls one overload allows: the positional arguments it requires
    # before and after its optional ones, how many optional ones, whether
    # it takes any number more, and its keywords. text is the parameters as
    # the signature writes them, and at is where the overload starts.
    Shape = Data.define(
      :required, #: Integer
      :optional, #: Integer
      :rest, #: bool
      :trailing, #: Integer
      :required_keywords, #: Array[String]
      :optional_keywords, #: Array[String]
      :keyword_rest, #: bool
      :text, #: String
      :at #: Place
    )

    # What the app's own signature files claim, by kind: each class and
    # module declaration; each superclass and module mixed in, by the
    # absolute name RBS gives it; and each constant and method declared.
    Claims = Data.define(
      :namespaces, #: Array[Claims::Namespace]
      :relations, #: Array[Claims::Relation]
      :constants, #: Array[Claims::Constant]
      :methods #: Array[Claims::Method]
    )

    class Claims
      # A declaration of a class or module: kind is "class" or "module".
      Namespace = Data.define(
        :name, #: String
        :kind, #: String
        :at #: Place
      )

      # A superclass or a module the owner mixes in: how is "superclass",
      # "include", "extend", or "prepend".
      Relation = Data.define(
        :owner, #: String
        :how, #: String
        :name, #: String
        :at #: Place
      )

      # A top-level constant's owner is Object.
      Constant = Data.define(
        :owner, #: String
        :name, #: String
        :at #: Place
      )

      # A method, an attribute's reader or writer, or an alias. visibility
      # is "public" or "private", or nil where the signature does not say,
      # as for an alias, which is as visible as what it names. shapes are
      # the overloads with their parameters written: `(?)` allows any call
      # and claims nothing about the parameters.
      Method = Data.define(
        :owner, #: String
        :name, #: String
        :singleton, #: bool
        :visibility, #: String?
        :shapes, #: Array[Shape]
        :at #: Place
      )

      # The names railscan asks the booted app about, by class or module:
      # every class or module the claims name, and the instance methods,
      # singleton methods, and constants claimed of it, each sorted. A
      # superclass or a mixin is asked about by the names of its owner's
      # ancestors, so it needs no name of its own here.
      #: () -> Hash[String, Hash[Symbol, Array[String]]]
      def request
        named = [
          *namespaces.map { [_1.name, nil, nil] }, *relations.map { [_1.owner, nil, nil] },
          *constants.map { [_1.owner, :constants, _1.name] }, *methods.map { [_1.owner, _1.singleton ? :singleton : :instance, _1.name] }
        ] #: Array[[String, Symbol?, String?]]
        named.group_by(&:first).sort.to_h do |owner, found|
          [owner, %i[instance singleton constants].to_h { |kind| [kind, found.filter_map { |_, of, name| name if of == kind }.uniq.sort] }]
        end
      end
    end

    # What a method with these parameters, as Method#parameters gives
    # them, does not take of the calls the overload allows, each said as
    # what the method does, such as "takes at most 1 positional argument".
    # Empty when it takes every one. It reads the two shapes only, so a
    # method that takes whatever it is given, such as a C method of arity
    # -1 or one that forwards with `...`, takes every call. Blocks are not
    # compared.
    # @rbs shape: Shape
    # @rbs parameters: Array[Facts::Parameter]
    #: (Shape, Array[Facts::Parameter]) -> Array[String]
    def self.refusals(shape, parameters)
      kinds = parameters.map(&:kind)
      required = kinds.count("req")
      most = required + kinds.count("opt")
      keyreq = parameters.filter_map { _1.name if _1.kind == "keyreq" }
      key = parameters.filter_map { _1.name if _1.kind == "key" }
      keyrest = kinds.include?("keyrest")
      keywords = keyrest || !keyreq.empty? || !key.empty?
      written = shape.required_keywords + shape.optional_keywords
      passes = !written.empty? || shape.keyword_rest
      # Ruby hands the keywords of a call to a method that takes none as one
      # more positional argument, a Hash, unless the method says **nil.
      hashed = passes && !keywords && !kinds.include?("nokey")
      least = shape.required + shape.trailing + (hashed && !shape.required_keywords.empty? ? 1 : 0)
      allowed = shape.required + shape.trailing + shape.optional + (hashed ? 1 : 0)

      refusals = [] #: Array[String]
      refusals << "needs #{positionals(required)}" if least < required
      if !kinds.include?("rest") && (shape.rest || allowed > most)
        refusals << (most.zero? ? "takes no positional arguments" : "takes at most #{positionals(most)}")
      end
      refusals << "takes no keywords" if passes && kinds.include?("nokey")
      return refusals unless keywords

      unless keyrest
        (written - keyreq - key).each { refusals << "takes no keyword #{_1}" }
        refusals << "takes no other keywords" if shape.keyword_rest
      end
      (keyreq - shape.required_keywords).each { refusals << "requires the keyword #{_1}" }
      refusals
    end

    # @rbs count: Integer
    #: (Integer) -> String
    def self.positionals(count)
      "#{count} positional argument#{count == 1 ? "" : "s"}"
    end
  end
end
