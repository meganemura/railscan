# frozen_string_literal: true
require_relative "break_transfer"
require_relative "break_dependents"

def report(file)
  JSON.parse(File.foreach(file).find { _1.start_with?("{") })
end

def slots(run)
  r = run.fetch("results")
  (r.fetch("methods")+r.fetch("variables")).to_h { |m| [m.fetch("name").to_sym,m["type"]] }
end

raise unless ARGV.size == 4
pairs = ARGV.each_slice(2).map do |before,after|
  old,base = [before,after].map { report(_1) }
  %w[source observed].each { |key| raise unless old.fetch(key) == base.fetch(key) }
  original = slots(old)
  held = slots(base)
  raise unless original.keys.sort == held.keys.sort && held.size == 22
  observed = base.fetch("observed")
  conflicts = original.keys.select do |name|
    type = original[name]
    type && (observed.fetch(name.to_s) - type.split(" | ")).any?
  end
  raise unless conflicts.size == 14 && conflicts.none? { held[_1] }
  candidates = BreakTransfer.solve(base.fetch("source"))
  raise unless candidates.keys.sort == (conflicts+[:argument]).sort
  candidates.each do |name,fact|
    raise if held[name] || fact[:verified]
    raise unless observed.fetch(name.to_s).sort == fact[:types].sort
  end
  proposed = held.merge(candidates.transform_values { _1.fetch(:result) })
  raise unless held.compact.all? { |name,t| proposed[name] == t }
  raise unless original.compact.keys - conflicts - held.compact.keys == [:chain,:nested,:overwritten]
  extra = BreakDependents.solve(base.fetch("source"))
  raise unless extra.keys.sort == [:chain,:nested,:overwritten]
  extra.each { |k,f| raise unless !proposed[k] && observed.fetch(k.to_s) == [f[:result]] }
  raise if BreakDependents.solve(base["source"].sub("x = 2","x = unknown"))[:overwritten]
  raise if BreakDependents.solve(base["source"].sub("break \"found\"", "break nil"))[:chain]
  raise if BreakDependents.solve(base["source"].sub("[2].each { break }","break 1"))[:nested]
  proposed.merge!(extra.transform_values { _1[:result] })
  p [original.compact.size,held.compact.size,proposed.compact.size,proposed.select { |_,t| !t }.keys]
  [original,held,proposed]
end
raise unless pairs.uniq.one?

require_relative "parameter_projection"
source = report(ARGV.last).fetch("source")
projection = lambda do |src|
  fn = Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode === n && n.name == :identity }
  ParameterProjection.derive(fn)
end
plan = projection.call(source)
raise unless plan && plan[:signature] == "def identity: [Input] (Input) -> Input"
raise if projection.call(source.sub("identity(x) = x","identity(x) = x.to_s"))
raise if projection.call(source.sub("identity(x) = x","identity(x) = (x = nil)"))
rbs = "class Transfers\n  #{plan[:signature]}\nend\n"
RBS::Parser.parse_signature(rbs)
puts rbs
