require "rbs"
require "json"
rows = JSON.parse(JSON.parse(STDIN.readlines.find { _1.start_with?('"[[') }))
raise unless rows.size==4
out = rows.map do |src,(sig,(ok,(offset,mode)))|
  raise unless ok && !offset && !mode
  text = src.pack("C*")
  direct = text.include?("self.record = x")
  fails = text.include?("raise()")
  decls = RBS::Parser.parse_signature(sig.pack("C*")).last
  raise unless decls.one? && decls.first.name.to_s=="Box" && decls.first.members.one?
  m = decls.first.members.first
  raise unless m.name==:run && m.kind==:instance && m.overloads.one?
  f = m.overloads.first.method_type.type
  raise unless f.required_positionals.map { _1.type.to_s }==["::Coupon"]
  t = f.return_type.to_s
  raise unless t==(fails ? "bot" : direct ? "::Coupon" : "false")
  [direct,fails,t]
end
raise unless out.map { _1.take(2) }.uniq.size==4
p out
