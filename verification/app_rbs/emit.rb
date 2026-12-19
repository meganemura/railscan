# frozen_string_literal: true

require "json"
require "digest"
require "rbs"

def pinned(file, hash)
  s = File.binread(file)
  raise file unless Digest::SHA256.hexdigest(s) == hash
  s
end

def chain(checks)
  raise unless checks.size == 2
  entries = %w[src dst].zip(checks).filter_map do |name,kind|
    next if kind == "missing"
    "(#{name},some #{{"model"=>1,"other"=>2}.fetch(kind)})"
  end
  "[#{entries.join(",")}]"
end

file, data, route = ARGV
csv = pinned(data, "06a226e62ae067408c4a63c7c5446f76fb0868a6f232452574930f82a38b4095")
app = pinned(route, "89b2e20c88ec534ad00a9895bebffc4a5c52db34e3acd6bd54d9930792580ad2")
_,_,decls = RBS::Parser.parse_signature(File.read(file))
raise unless decls.one? && decls.first.name.to_s == "FactoryBot::Syntax::Methods"
defs = decls.first.members.select { _1.name == :create }
raise unless defs.one?
rows = defs.first.overloads.map { _1.method_type.location.source }
raise unless rows.size == 3 && rows.pop == "(untyped name, *untyped traits_and_overrides) ?{ (untyped) -> untyped } -> untyped"
puts "import Replay\nopen AppRBS"
rows.each_with_index do |raw,i|
  raise unless raw.ascii_only? && raw.match?(/\A[\w :*,?{}()\->]+\z/)
  fixed = raw.sub(" ?{ (untyped) -> untyped }","")
  puts <<~LEAN
    example : #{raw.dump} = render "domain" base.model #{i==1} true ∧
        fragment #{raw.dump} "domain" #{i==1} true base true = false ∧
        fragment #{fixed.dump} "domain" #{i==1} false base true = #{i==0} := by decide +kernel
  LEAN
end
csv.each_line do |line|
  row = JSON.parse(line)
  row.fetch("before").zip(row.fetch("after")).each do |b,a|
    b.fetch("checks").zip(a.fetch("checks")).each_with_index do |(pre,post),i|
      same = b.fetch("values").fetch(i) == a.fetch("values").fetch(i)
      puts <<~LEAN
        -- #{row.fetch("mode")} group ending #{b.fetch("hi")} receiver #{i}
        example : let site : Flow.Site := ⟨#{chain(pre)},#{chain(post)},src,true⟩
          checks "fixture" complete base.model [create base true] = true ∧
          testSite site {complete with lexical := #{b.fetch("scope").empty? && a.fetch("scope").empty?}} = #{same} ∧
          testSite site observed = false := by decide +kernel
      LEAN
    end
  end
end
JSON.parse(app).each do |r|
  ops = r.fetch("ops").map { ".#{_1}" }.join(",")
  expr = "route .#{r.fetch("start")} [#{ops}]"
  raise if r.fetch("accepted")
  puts <<~LEAN
    example : agrees #{r.fetch("conditional").dump} [#{expr}] = true ∧
        checks "fixture" observed "::String" [#{expr}] = false := by decide +kernel
  LEAN
end
limited = File.read(ARGV.fetch(3)).delete_prefix("  def create: ").split("\n    | ")
raise unless limited.size == 3 && limited.pop == "(untyped name, *untyped traits_and_overrides) ?{ (untyped) -> untyped } -> untyped"
limited.each_with_index do |text,i|
  trait = i.zero? ? "none" : '(some "github_with_selector")'
  puts <<~LEAN
    example : #{text.dump} = narrow "domain" base.model #{trait} ∧
      create base true = some "::Domain" ∧ create base false = none := by decide +kernel
  LEAN
end
