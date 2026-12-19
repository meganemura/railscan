require "json"
raise unless ARGV.size == 2
texts = ARGV.map do |path|
  first,last = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  partial = last.fetch("partial")
  raise unless first["before"]["calls"] == last["after"]["calls"]
  raise unless [first["before"],last["after"]].all? { _1["diagnostics"].empty? && _1["failed"].empty? }
  raise unless partial["missing"].map { _1.take(2) } == [["q","@query"]]
  raise unless partial["exits"].map { _1["method"] }.sort == %w[order_value page_value]
  raise unless partial["text"].lines.grep(/def (?:text|number|record|self.cold): .* -> untyped$/).size == 4
  partial["text"]
end
raise unless texts.uniq.one?
