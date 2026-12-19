# frozen_string_literal: true
require "rbs"
require "json"

# Compare an input/result pair under one substitution. No inference of an
# entry contract, no widening of accepted inputs and no signature edits.
module SpecializeSlots
  module_function

  def atoms(t)
    case t
    when RBS::Types::Optional
      atoms(t.type) + ["nil"]
    when RBS::Types::Union
      t.types.flat_map { atoms(_1) }
    when RBS::Types::Bases::Nil
      ["nil"]
    when RBS::Types::ClassInstance
      raise ArgumentError unless t.args.empty? && t.name.absolute?
      [t.to_s]
    else
      raise ArgumentError
    end
  end

  def compare(signature,slots)
    m = RBS::Parser.parse_method_type(signature)
    return unless m.type_params.one? && m.type.is_a?(RBS::Types::Function)
    binder = m.type_params.first
    return if binder.upper_bound
    param = m.type.required_positionals.first
    return unless param && RBS::Types::Variable === param.type && param.type.name == binder.name
    name = param.name.to_s
    return unless slots[name] && slots["return"]
    input = RBS::Parser.parse_type(slots.fetch(name))
    target = RBS::Parser.parse_type(slots.fetch("return"))
    atoms(input)
    sub = RBS::Substitution.build([binder.name],[input])
    result = m.type.return_type.sub(sub)
    return unless atoms(result).uniq.sort == atoms(target).uniq.sort
    {parameter:name,binder:binder.name,input:input.to_s,projected:result.to_s,target:target.to_s,
      condition:"input contract assumed; other arguments and caller coverage unchecked",verified:false}
  rescue ArgumentError, RBS::ParsingError
    nil
  end
end

if $PROGRAM_NAME == __FILE__
  ledger,tsv = ARGV
  rows = File.readlines(tsv,chomp:true).drop(1).map { _1.split("\t") }
  raise "duplicate slot" unless rows.map { _1.take(4) }.uniq.size == rows.size
  data = rows.group_by { _1.take(3) }
  JSON.parse(File.read(ledger)).fetch("evidence").each do |entry|
    owner,kind,name = entry["key"]
    slots = data.fetch(["::"+owner,(kind=="singleton").to_s,name],[]).to_h { [_1[3],_1[4]] }
    projection = SpecializeSlots.compare(entry.fetch("after"),slots)
    puts JSON.generate(projection.merge(key:entry["key"])) if projection
  end
end
