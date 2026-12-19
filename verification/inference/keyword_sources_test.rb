require_relative "keyword_sources"

def fields(src)
  t = Prism.parse(src)
  raise unless t.success?
  parents = []
  n = t.value.statements.body.first
  if n.block
    parents << n
    n = n.block.body.body.first
  end
  KeywordSources.sources(n,parents,%w[code body])&.map { _1.take(2) }
end
raise unless fields('f(x, code: "x", body: nil)')==[["code","::String"],["body","nil"]]
raise unless fields('[{a: 1},{body: "a"}].each { |v| f(x, **v) }')==[["body","::String"]]
raise unless fields('f(x, body: [x].to_json)')==[["body","::String"]]
raise if fields('f(x, **external)')
raise if fields('rows.each { |v| f(x, **v) }')
raise if fields('[{code: 1}].each { |v| f(x, **v) }')
raise if fields('[{code: "a"}].each { |v| v.clear; f(x, **v) }')
raise if fields('f(x, body: unknown)')
