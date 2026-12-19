# frozen_string_literal: true
require "json"
require "rbs"

# Explicit defs are counted from source, not from the subset emitted.
require_relative "relation_constructor"
require_relative "relation_transfer"

def inventory
  source = ConstructorCase.add(File.read(File.join(__dir__,"relation_cases.rb")))
  desk = RelationTransfer::SOURCE
  desk = desk.sub("  private","  def external(value) = stash(value)\n  private") if ENV["EXTERNAL"]
  desk = desk.sub("  private","  def forward(arg) = external(arg)\n  private") if ENV["RELAY"]
  definitions = Prism.parse(source+"\n"+desk).value.statements.body.grep(Prism::ClassNode).flat_map do |host|
    host.body.body.grep(Prism::DefNode)
  end
  raise unless definitions.map(&:name).uniq.size == definitions.size
  definitions.to_h { [_1.name,_1.parameters&.requireds&.size.to_i] }
end

def measure(rows,methods,desk)
  signatures = methods.fetch("text") + methods.fetch("declarations").grep(/def (visible\?|prepare):/)
  signatures.concat(desk.lines.grep(/def /))
  code = "class Sample\n" + signatures.join + "end\n"
  decls = RBS::Parser.parse_signature(code).last.first.members.to_h { [_1.name,_1.overloads.fetch(0).method_type.type] }
  complete = partial = missing = answers = inputs = 0
  rows.each do |name,arity|
    f = decls[name]
    raise if f && f.required_positionals.size != arity
    typed = f ? f.required_positionals.count { !_1.type.to_s.include?("untyped") } : 0
    result = f && !f.return_type.to_s.match?(/untyped|void/) ? 1 : 0
    inputs += typed
    answers += result
    if result + typed == arity + 1
      complete += 1
    elsif result + typed > 0
      partial += 1
    else
      missing += 1
    end
  end
  storage = desk.include?("@current:") ? 1 : 0
  {returns:[answers,rows.size],arguments:[inputs,rows.values.sum],explicit_ivar:[storage,1],
   complete:,partial:,missing:,derived:answers+inputs+storage,total:rows.size+rows.values.sum+1}
end

ARGV.each do |path|
  steps = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  baseline = steps.find { _1["stage"] == "base" }
  input = steps.find { _1["before"] }
  client = steps.find { _1["stage"] == "client" }
  puts JSON.generate(base:measure(inventory,baseline,input.fetch("before")),
    final:measure(inventory,client,steps.last.fetch("candidate")))
end
