require "json"
raise unless ARGV.size == 2
pairs = ARGV.map do |path|
  first,last = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  a = first.fetch("before")
  b = last.fetch("after")
  sites = ->(snapshot) { snapshot.fetch("calls").map { _1.values_at("line","name","kind","reached") } }
  raise unless sites.call(a) == sites.call(b) && a["failed"].empty? && b["failed"].empty?
  raise unless a["diagnostics"] == b["diagnostics"] && a["diagnostics"].map(&:first) == [19,24]
  raise unless last["evidence"].size == 8
  before = first.fetch("raw")
  after = last.fetch("candidate")
  raise unless after.include?("def conditional: [X] (X x)") && after.lines.grep(/def other: .* -> untyped$/).one?
  raise unless last["evidence"].find { _1["name"] == "required" }["raises"] == ["::KeyError"]
  if after.include?("def second:")
    raise unless after.lines.grep(/def second: .* -> ::String$/).one?
    raise unless b["bodies"].find { _1["name"] == "second" }["body"] == "untyped"
  end
  p [path,a["calls"].map { _1["kind"] }.tally,[before,after].map { |s| s.lines.grep(/^  def /).reject { _1.end_with?(" -> untyped\n") }.size }]
  after
end
raise unless pairs.uniq.one?
