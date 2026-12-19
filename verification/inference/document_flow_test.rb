require_relative "document_flow"

src = <<~'SOURCE'
  def get
    pair = [ ENV["D"].presence, Store.first&.items ]
    @cache = resolve(pair) unless @cache
  end
  def resolve(pair)
    raw, stored = pair
    docs = parse(raw) || stored
    Result.new(pair, docs, build(docs)).freeze
  end
  def parse(raw)
    if raw
      x = JSON.parse(raw)
      x.is_a?(Array) ? x : [ x ]
    end
  rescue JSON::ParserError
    nil
  end
  def build(docs)
    Array(docs).filter_map { |e| normalize(e) }.map { |a| new(**a) }.freeze
  end
  def normalize(e)
    e if e.is_a?(Hash)
  end
SOURCE
def infer(src)
  t = Prism.parse(src)
  raise unless t.success?
  DocumentFlow.links(t.value.statements.body,"Store","items")
end
raise unless infer(src)&.map(&:name)==%i[get parse resolve build normalize]
raise if infer(src.sub("|| stored","|| external"))
raise if infer(src.sub("ENV","OTHER"))
raise if infer(src.sub("JSON.parse(raw)","JSON.parse(raw, symbolize_names: true)"))
raise if infer(src.sub("@cache =","pair = other; @cache ="))
raise if infer(src.sub("normalize(e)","normalize(other)"))
raise unless Array(JSON.parse('{"key":null}'))==[["key",nil]]
