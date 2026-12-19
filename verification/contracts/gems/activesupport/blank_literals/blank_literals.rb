# frozen_string_literal: true

# The contract of blank? and present? of nil, false, and true: each body
# in Active Support is one literal, so nil.present? gives false and
# nil.blank? gives true. A checker drops nil from a value after a guard
# with either only when the type says so. README.md beside this file says
# what it stands on.
#
# Boundary: this file reads what the conformance saw and writes
# signatures. It loads no gem of the application;
# blank_literals_conformance.rb does.

require "prism"
require_relative "../../../contract"

module Contracts
  class BlankLiterals < Contract
    about "blank? and present? of nil, false, and true give the literal that each body is: nil and false are blank, true is present."
    # core_ext gives Object's blank? and present? bool first; these are
    # narrower declarations of the same names on three of its subclasses.
    after "core_ext"

    # The literal that blank? and present? give, for each owner.
    LITERALS = { "NilClass" => [true, false], "FalseClass" => [true, false], "TrueClass" => [false, true] }.freeze

    # A closed Boolean expression. No sends (even ! can be overridden),
    # implicit conversions, local reads, or discarded statements.
    def self.expression(node)
      case node
      when Prism::TrueNode then true
      when Prism::FalseNode then false
      when Prism::StatementsNode
        expression(node.body.first) if node.body.one?
      when Prism::ParenthesesNode
        expression(node.body)
      when Prism::AndNode, Prism::OrNode
        left = expression(node.left)
        right = expression(node.right)
        [node.is_a?(Prism::OrNode), left, right] unless left.nil? || right.nil?
      end
    end

    def self.bodies(source)
      parsed = Prism.parse(source)
      return unless parsed.success?
      found = {}
      lines = {}
      definitions = Sigfactory::Bodies.of(source).group_by { _1.key.sub(/@\d+\z/, "") }
      parsed.value.statements.body.grep(Prism::ClassNode).each do |klass|
        owner = klass.constant_path.slice
        next unless LITERALS.key?(owner) && klass.body.is_a?(Prism::StatementsNode)
        klass.body.body.grep(Prism::DefNode).each do |method|
          next if method.receiver || !%i[blank? present?].include?(method.name)
          key = "#{owner}##{method.name}"
          return if found.key?(key) || method.parameters
          defs = definitions.fetch(key, [])
          return unless defs.one? && defs.first.range == (method.location.start_offset...method.location.end_offset)
          lines[key] = method.location.start_line
          body = expression(method.body)
          return if body.nil?
          found[key] = body
        end
      end
      { expressions: found, definition_lines: lines } if found.size == LITERALS.size * 2
    end

    derives "the closed Boolean expression of each nullary instance method"
    stands_on "activesupport",
      "lib/active_support/core_ext/object/blank.rb" => LITERALS.flat_map { |owner, (blank, present)|
        ["#{owner}#blank?: #{blank}", "#{owner}#present?: #{present}"]
      } do |source|
        bodies(source)
      end
    at_run_time "the receiver", free: "each body is one literal and reads nothing, not even self"
    # It calls each method on nil, false, and true, and reads where Ruby
    # finds each one.
    observed_by "blank_literals_conformance"
    assumes "no file of the application defines blank? or present? again on NilClass, FalseClass, or TrueClass"

    # The types the gem ships, which the pipeline writes too. A literal and
    # not bool: Steep and scarp drop nil after `x.present?` only when nil's
    # present? gives false.
    LITERALS.each do |owner, (blank, present)|
      gives "#{owner}#blank?", "() -> #{blank}", by: ["#{owner}#blank?"]
      gives "#{owner}#present?", "() -> #{present}", by: ["#{owner}#present?"]
    end

    # What the conformance must see: what each call gave, and the file
    # Ruby names for each method.
    GAVE = LITERALS.to_h { |owner, (blank, present)| [owner, [blank, present]] }
    FILE = "lib/active_support/core_ext/object/blank.rb"
    SEEN = { "gave" => GAVE, "files" => LITERALS.keys.to_h { [_1, [FILE, FILE]] } }.freeze

    # Propose a result from the AST. Lean separately checks the actual RBS.
    def self.result(expr)
      return expr unless expr.is_a?(Array)
      stop, left, right = expr
      result(left) == stop ? stop : result(right)
    end

    def self.write(page)
      page.observed(**SEEN)
      expressions = page.sources.fetch(FILE).fetch(:expressions)
      LITERALS.each do |owner, expected|
        blank, present = %w[blank? present?].map { result(expressions.fetch("#{owner}##{_1}")) }
        raise "body disagrees with shipped types for #{owner}" unless [blank, present] == expected
        page.add("class ::#{owner}\n  def blank?: () -> #{blank}\n  def present?: () -> #{present}\nend\n")
      end
    end

    # Decode only data constructors, never Lean source from the report.
    def self.term(expr)
      case expr
      in true | false then "(.lit #{expr})"
      in [true | false => stop, left, right]
        "(.short #{stop} #{term(left)} #{term(right)})"
      end
    end

    def self.certify(lean, report, signatures)
      bodies = report.fetch("sources").fetch(FILE).fetch("expressions")
      LITERALS.each_key do |owner|
        %w[blank? present?].each do |name|
          key = "#{owner}##{name}"
          expr = term(bodies.fetch(key))
          declarations = signatures.methods(owner, name, kind: :instance)
          raise "expected one closed declaration of #{key}" unless declarations.one? && !declarations.first.overloading?
          types = declarations.first.overloads.map { _1.method_type.to_s }
          value = { ["() -> true"] => "true", ["() -> false"] => "false" }.fetch(types)
          lean.state "∀ v, Runs #{expr} v ↔ v = #{value}",
            by: "exact_type #{expr} #{value} (by decide +kernel)", about: key
        end
      end
    end

    # The uses name only nil, false, and true, so they hold whether or not
    # a stage before declared present? on any other class.
    def self.examples(probe, _report)
      probe.accepts "nil.present?", as: "false"
      probe.accepts "value.present? ? value : true", value: "true?", as: "true"
      probe.accepts "value.blank? ? true : value", value: "true?", as: "true"
      probe.accepts "flag.blank?", flag: "bool", as: "bool"
      probe.refuses "value", value: "true?", as: "true"
      probe.refuses "nil.blank?", as: "false"
      probe.refuses "nil.present?(1)", as: "false", because: "Ruby::UnexpectedPositionalArgument"
    end
  end
end
