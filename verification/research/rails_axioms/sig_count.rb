# frozen_string_literal: true

# Counts the same slots as derived.rb, but from the final signatures of a
# run instead of its results.json, so a stage that rewrites the signatures
# (an overlay that never touches results.json) can be counted on the same
# table. A slot is derived when the first overload of the method in the
# RBS gives it a type that is not bare `untyped`; a type with an untyped
# inside still counts, and is listed as nested.
#
#   ruby sig_count.rb <facts.json> <sig dir> [<results.json>]
#
# With a results.json it also prints each slot where the two counts differ,
# which calibrates this counter against derived.rb.
require "json"
require "rbs"
require_relative "derived"

module SigCount
  module_function

  def untyped?(type) = type.is_a?(RBS::Types::Bases::Any)

  def nested?(type)
    return false if untyped?(type)
    found = false
    type.each_type { found ||= untyped?(_1) || nested?(_1) } if type.respond_to?(:each_type)
    found
  end

  # [owner, singleton, name] => { "result" => type, "params" => { name => type } }
  def methods(dir)
    out = {}
    Dir.glob("#{dir}/**/*.rbs").sort.each do |file|
      _, _, decls = RBS::Parser.parse_signature(File.read(file))
      walk(decls, nil, out)
    end
    out
  end

  def walk(decls, prefix, out)
    decls.each do |d|
      case d
      when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
        name = d.name.absolute? ? d.name.to_s : "#{prefix || ""}::#{d.name}"
        d.members.each do |m|
          case m
          when RBS::AST::Members::MethodDefinition
            singletons = m.kind == :singleton_instance ? [false, true] : [m.kind == :singleton]
            func = m.overloads.first&.method_type&.type
            next unless func.is_a?(RBS::Types::Function)
            params = {}
            (func.required_positionals + func.optional_positionals + func.trailing_positionals).each { params[_1.name.to_s] = _1.type if _1.name }
            params[func.rest_positionals.name.to_s] = func.rest_positionals.type if func.rest_positionals&.name
            func.required_keywords.merge(func.optional_keywords).each { |k, p| params[k.to_s] = p.type }
            params[func.rest_keywords.name.to_s] = func.rest_keywords.type if func.rest_keywords&.name
            singletons.each { out[[name, _1, m.name.to_s]] = { "result" => func.return_type, "params" => params } }
          end
        end
        walk(d.members.grep(RBS::AST::Declarations::Base), name, out)
      end
    end
  end

  def slots(facts, dir)
    rbs = methods(dir)
    table = {}
    nested = []
    facts.fetch("namespaces").each do |namespace|
      owner = "::#{namespace.fetch("name")}"
      namespace.fetch("defined_methods").each do |method|
        key = [owner, method.fetch("singleton"), method.fetch("name")]
        sig = rbs[key]
        names = method.fetch("parameters").filter_map { _1[1] if _1[0] != "block" }
        # Signatures writes `void` on every initialize, whatever results.json
        # decided, so it says nothing about a derived result.
        result = sig && !untyped?(sig["result"]) && !(method.fetch("name") == "initialize" && sig["result"].is_a?(RBS::Types::Bases::Void))
        nested << [key, "result"] if result && nested?(sig["result"])
        params = names.to_h do |n|
          t = sig && sig["params"][n.to_s]
          typed = !t.nil? && !untyped?(t)
          nested << [key, n.to_s] if typed && nested?(t)
          [n.to_s, typed]
        end
        table[key] = { "result" => result, "reason" => nil, "params" => params }
      end
    end
    [table, nested]
  end
end

if $PROGRAM_NAME == __FILE__
  facts = JSON.parse(File.read(ARGV.fetch(0)))
  table, nested = SigCount.slots(facts, ARGV.fetch(1))
  s = Derived.summary(table)
  puts "| | count |", "| --- | ---: |"
  s.each { puts "| #{_1} | #{_2} |" }
  puts "nested untyped (counted): #{nested.size}"
  if (results = ARGV[2])
    other = Derived.slots(facts, JSON.parse(File.read(results)))
    diff = table.filter_map do |k, v|
      o = other[k]
      next if o["result"] == v["result"] && o["params"] == v["params"]
      "  #{k[0]}#{k[1] ? "." : "#"}#{k[2]}: sig result #{v["result"]} params #{v["params"]} / results.json result #{o["result"]} params #{o["params"]}"
    end
    puts "differs from results.json: #{diff.size}", *diff.first(40)
  end
end
