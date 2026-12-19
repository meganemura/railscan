# frozen_string_literal: true
require "digest"
require "json"
require "rbs"

checked, routes, callers = ARGV
def pinned(file,sha)
  bytes = File.binread(file)
  raise file unless Digest::SHA256.hexdigest(bytes) == sha
  bytes
end

r = JSON.parse(pinned(routes,"89b2e20c88ec534ad00a9895bebffc4a5c52db34e3acd6bd54d9930792580ad2"))
before,after = JSON.parse(pinned(callers,"821dc090e5e394a6709f68384705a1da7c4e9b498dc825055f347f94dde81478"))
members = RBS::Parser.parse_signature(File.read("#{checked}/sig/models.rbs")).last
  .grep(RBS::AST::Declarations::Class).flat_map do |decl|
    decl.members.grep(RBS::AST::Members::MethodDefinition).map { [decl.name.to_s,_1] }
  end

rows = lambda do |klass,method|
  list = members.select { |owner,m| owner == klass && m.name.to_s == method }
  "[" + list.map do |owner,m|
    text = m.location.source
    raise "outside supported grammar" unless text.match?(/\A[\w: .?{}()|>\-]+\z/)
    "⟨#{owner.dump},#{text.dump}⟩"
  end.join(",") + "]"
end
puts "import Shop\nopen AppRBS AppRBS.Shop"
r.each do |x|
  source = pinned("#{checked}/#{x.fetch("path")}",x.fetch("digest"))
  expr = source.byteslice(Range.new(*x.fetch("range"),true))
  raise unless expr.end_with?(")") && expr.include?("order_path(")
  head = x.fetch("singleton") ? "pathOf" : "path"
  raw = rows.call("::#{x.fetch("owner")}",x.fetch("method"))
  ops = ".#{x.fetch("start")} [#{x.fetch("ops").map { ".#{_1}" }.join(",")}]"
  puts "def #{head}Rows : List Member := #{raw}"
  if head == "pathOf"
    puts <<~LEAN
      example : derives pathOf pathOfRows #{ops} = true ∧
          derives pathOf (pathOfRows ++ pathOfRows) #{ops} = false ∧
          derives pathOf pathOfRows .root [.application,.routes,.urlsOnly,.path] = false ∧
          derives pathOf [] #{ops} = false ∧
          derives pathOf [⟨pathOf.owner,render pathOf "::Integer"⟩] #{ops} = false ∧
          checks "shop" observed "::String" [route #{ops}] = false := by decide +kernel
    LEAN
  else
    puts "example : binds path pathRows \"untyped\" ∧ derives path pathRows #{ops} = false := by decide +kernel"
  end
end
before.zip(after).each do |a,b|
  src = pinned("#{checked}/#{a.fetch("file")}",a.fetch("digest"))
  raise unless src.byteslice(a.fetch("offset"),8) == "find_by!"
  keys = %w[file digest offset line caller]
  raise unless a.fetch_values(*keys) == b.fetch_values(*keys)
  raise unless (a.fetch("outcome") == b.fetch("outcome")) == (a.fetch("line") == 13)
  exits = [a,b].map do |x|
    event = x.fetch("edges").last
    raise unless event.first == "return"
    event.last ? ".model" : ".other"
  end
  name = a.fetch("caller")
  raw = rows.call("::DeliveryStatus",name)
  puts <<~LEAN
    example : binds (delivery #{name.dump}) #{raw} "untyped" ∧
        fits [#{exits.join(",")}] = false := by decide +kernel
  LEAN
end
