# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "768a17f49ebac49ba5fb60c55ef1b6fcf276478e81d093683c3fb80fa289a12f"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "f56c4e5649f3990fd3a2397359ce3b2df2bee912c7bbeb85a3142021a7849e18"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
emit = lambda do |i,types,deps|
  next unless (deps & cut).empty?
  r = defs.fetch(i)
  owner,side,name = r[:key]
  raise unless r[:slots].size == types.size && r[:signature].all? { _1.first == "req" }
  decl = "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{types[0...-1].join(", ")}) -> (#{types.last})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == r[:key] &&
    f.required_positionals.map { _1.type.to_s }+[f.return_type.to_s] == types
  r[:slots].zip(types).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
  end
  fragment << decl
end

# A location-scoped conditional contract, never inferred from a '?' suffix.
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
require "tempfile"
schema = Bridge133.sha("#{root}/db/schema.rb")
raise unless schema == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
r = defs.fetch(650)
raise unless r[:params] == %w[bad bad_total good good_total]
env = r[:params].each_with_index.to_h { |x,i| [x,"(input #{i})"] }
translate = lambda do |n|
  case n
  when Prism::LocalVariableReadNode then env.fetch(n.name.to_s)
  when Prism::ConstantReadNode
    raise unless n.name == :SMOOTHING
    "smoothing"
  when Prism::IntegerNode
    raise unless n.value == 1
    "one"
  when Prism::ParenthesesNode
    raise unless n.body.body.one?
    translate.call(n.body.body.first)
  when Prism::CallNode
    raise unless n.arguments.arguments.one? && !n.block && !n.safe_navigation?
    arg = translate.call(n.arguments.arguments.first)
    if n.receiver.slice == "Math"
      raise unless [:log,:sqrt].include?(n.name)
      "(#{n.name} #{arg})"
    else
      op = {:+ =>"add", :- =>"sub", :/ =>"div"}.fetch(n.name)
      "(binary .#{op} #{translate.call(n.receiver)} #{arg})"
    end
  else raise n.slice
  end
end
*assigns,pair = r[:node].body.body
assigns.each do |n|
  raise unless Prism::LocalVariableWriteNode === n
  env[n.name.to_s] = translate.call(n.value)
end
raise unless Prism::ArrayNode === pair && pair.elements.size == 2
x,y = pair.elements.map(&translate)
laws = {
  "pluck"=>"hotspot_term_counts.term String NOT NULL, bad_doc_count Integer NOT NULL, map(&:first)",
  "fts"=>"SQLite fts5vocab row term String and doc Integer, select_rows, flat_map and to_h",
  "count"=>"ungrouped AR count Integer, subtraction and max on Integers",
  "dispatch"=>"refresh! call sites, stable builtins and schema, no other inputs",
  "numeric"=>"SMOOTHING 0.5 and NumericFlow.API, immutable locals, fresh tuple at return"
}
raise unless (cut-laws.keys).empty?
plans = [
  [652,["::Array[::String]","::Hash[::String, ::Integer]"],%w[pluck fts dispatch]],
  [650,["::Integer"]*4+["[ ::Float, ::Float ]"],laws.keys]
]
plans.each { |i,ts,_| emit.call(i,ts,[]) }
full = fragment.dup
fragment.clear
a = JSON.parse(File.read("#{prior}/actual.json"))
proof = File.read("#{__dir__}/Numeric.lean")+<<~LEAN
  def first : E := #{x}
  def second : E := #{y}
  theorem tuple {a ρ v w} (inputs : ∀ i, kind (ρ i) = .int)
      (l : Run a ρ first v) (r : Run a ρ second w) :
      kind v = .float ∧ kind w = .float := by
    rw [sound inputs l, sound inputs r]
    exact ⟨rfl,rfl⟩
  set_option maxRecDepth 4096 in
  theorem rendered {a ρ v w} (inputs : ∀ i, kind (ρ i) = .int)
      (l : Run a ρ first v) (r : Run a ρ second w) :
      (signature (kind v) (kind w)).toUTF8.data = (#{JSON.generate(full)} : String).toUTF8.data := by
    obtain ⟨hv,hw⟩ := tuple inputs l r
    rw [hv,hw]
    rfl
  #print axioms rendered
  #print axioms NumericFlow.hash
  end NumericFlow
LEAN
log = Tempfile.create(["Numeric",".lean"]) do |f|
  f.write(proof)
  f.flush
  msg,status = Open3.capture2e("lean",f.path)
  raise msg unless status.success? && !msg.match?(/warning|sorryAx/)
  msg
end
plans.each { emit.call(*_1) }
Dir.mkdir(out)
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/Tuple.lean",proof)
File.write("#{out}/numeric.json",JSON.pretty_generate({schema:schema,digest:digest,stats:stats,
  cut:cut,plans:plans,laws:laws,source:[645,652,650].map { defs.fetch(_1)[:body] },log:log}))
p stats
