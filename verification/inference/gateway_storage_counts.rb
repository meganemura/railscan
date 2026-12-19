# frozen_string_literal: true
# Fixed synthetic denominator, independent of the generated declarations.
require "json"
require "rbs"
names = %w[report_total report_optional report_copy report_passthrough store last dispatch recent].freeze
fields_expected = %w[@last]
if ENV.fetch("FORWARD","off") != "off"
  names += %w[save maybe_save saved stash]
  fields_expected << "@saved"
end
slots = names.to_h { |name| [name,%w[last recent saved].include?(name) ? %w[result] : %w[input result]] }
reports = ARGV.map do |file|
  entries = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }.select { _1.key?("text") }
  raise "missing arm" unless entries.map { _1.fetch("enabled") } == [false,true,false]
  raise "boot" unless entries.map { _1.fetch("boot") }.uniq.one?
  values = entries.map do |entry|
    members = RBS::Parser.parse_signature("class Probe\n#{entry.fetch("text").join}end\n").last.first.members
    types = {}
    members.each do |m|
      if RBS::AST::Members::MethodDefinition === m
        key = m.name.to_s
        raise "shape" unless slots.key?(key) && m.overloads.one? && !types.key?([key,"result"])
        f = m.overloads.first.method_type.type
        raise "parameter count" unless f.required_positionals.size == slots.fetch(key).size-1
        types[[key,"result"]] = f.return_type.to_s
        types[[key,"input"]] = f.required_positionals.first.type.to_s if f.required_positionals.one?
      elsif RBS::AST::Members::InstanceVariable === m
        raise "field" unless fields_expected.include?(m.name.to_s) && !types.key?([m.name.to_s,"field"])
        types[[m.name.to_s,"field"]] = m.type.to_s
      end
    end
    typed = types.reject { |_,s| s.match?(/\b(?:untyped|void|bot)\b/) }
    state = slots.map do |name,fields|
      n = fields.count { typed.key?([name,_1]) }
      n.zero? ? "missing" : n == fields.size ? "complete" : "partial"
    end
    {boot:entry["boot"],denominator:slots.values.sum(&:size)+fields_expected.size,kind:typed.keys.map(&:last).tally,
     methods:state.tally,types:typed.to_h { |k,v| [k.join("."),v] }}
  end
  raise "withdrawal" unless values.first == values.last
  raise "loss or change" unless values.first[:types].all? { |k,v| values[1][:types][k] == v }
  puts JSON.generate(values.take(2))
  values
end
raise "checker difference" unless reports.uniq.one?
