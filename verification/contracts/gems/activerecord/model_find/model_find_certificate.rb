# frozen_string_literal: true

# Writes the certificate of the `find` contract for one run: a Lean file
# that hands the checker of `ModelFind.lean` the overloads of `find` as
# the written RBS holds them, for each model the report names. Lean decides
# whether each result is the one its form gives; this file only decodes
# the RBS and compares no result itself.
#
# The two sides come from two places on purpose. The generator writes the
# overloads from text of its own, and the checker's table of results is
# the Lean model's, which two theorems hold to the model of `find`. So a
# result that the generator drops, adds, or changes is refused, and so is
# a model that the report names and the RBS gives no `find`.

require "json"
require "rbs"
require_relative "model_find"

# The contract's own folder of a run: report.json and signature.rbs in,
# Checks.lean out.
output = ARGV.fetch(0)
report = JSON.parse(File.read(File.join(output, "report.json")))
declarations = RBS::Parser.parse_signature(File.read(File.join(output, "signature.rbs"))).last
type = ->(text) { RBS::Parser.parse_type(text) }
ONE = [Contracts::ModelFind::ID, Contracts::ModelFind::SCALAR].map(&type)
LIST = type.call("::Array[#{Contracts::ModelFind::ID}]")
RAW = type.call(Contracts::ModelFind::RAW)
RECORDS = type.call("::Array[instance]")
BLOCK = RBS::Parser.parse_method_type("() { (instance) -> boolish } -> void").block.type

# A Lean string literal. A type that is none the contract writes goes to
# Lean as its own text, and Lean refuses it; one that would need an escape
# is not one this file can hand over as it is.
word = lambda do |text|
  raise "Not a plain name: #{text.inspect}" unless text.match?(/\A[ -~]+\z/) && !text.match?(/["\\]/)
  "\"#{text}\""
end
parameter = lambda do |given|
  if ONE.include?(given) then "id"
  elsif given == LIST then "ids"
  elsif given == RAW then "raw"
  else given.to_s
  end
end
result = lambda do |given|
  case given
  when RBS::Types::Union then given.types.flat_map(&result)
  when RBS::Types::Optional then result.call(given.type) + ["nil"]
  when RBS::Types::Bases::Instance then ["record"]
  when RBS::Types::Bases::Nil then ["nil"]
  else [given == RECORDS ? "records" : given.to_s]
  end
end
overload = lambda do |written|
  function = written.method_type.type
  block = written.method_type.block
  # The shape around the result, which no theorem speaks of. A change here
  # is a change of the contract, not of an application.
  plain = written.method_type.type_params.empty? && function.optional_positionals.empty? &&
    function.trailing_positionals.empty? && function.required_keywords.empty? &&
    function.optional_keywords.empty? && function.rest_keywords.nil?
  raise "Find signature changed: #{written.method_type}" unless plain
  raise "Find block changed: #{written.method_type}" unless block.nil? || (block.required && block.type == BLOCK)
  rest = function.rest_positionals
  raise "Find rest changed: #{written.method_type}" unless rest.nil? || ONE.include?(rest.type)
  params = function.required_positionals.map { word.call(parameter.call(_1.type)) }
  returns = result.call(function.return_type).map(&word)
  "{ params := [#{params.join(", ")}], rest := #{!rest.nil?}, block := #{!block.nil?}, returns := [#{returns.join(", ")}] }"
end

lean = ["import ModelFind", "open Sigfactory.ModelFind"]
report.fetch("models").each_with_index do |owner, index|
  raise "Not a class name: #{owner.inspect}" unless owner.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
  finds = declarations.select { _1.is_a?(RBS::AST::Declarations::Class) && _1.name.to_s == "::#{owner}" }
    .flat_map(&:members).select { _1.is_a?(RBS::AST::Members::MethodDefinition) && _1.name == :find }
  raise "#{owner} declares find more than once" if finds.size > 1
  raise "#{owner}.find is not a method of the class alone" unless finds.all? { _1.kind == :singleton }
  # A model with no `find` in the RBS hands Lean no overload, and the
  # checker refuses a list that lacks a form.
  written = finds.flat_map(&:overloads).map(&overload)
  lean << "/-- #{owner}.find -/"
  lean << "theorem emitted_#{index} : accepts [#{written.join(",\n  ")}] = true := by decide"
end
File.write(File.join(output, "Checks.lean"), lean.join("\n") + "\n")
