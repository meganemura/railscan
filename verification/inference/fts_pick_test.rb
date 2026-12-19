require_relative "fts_pick"
require "sqlite3"

db = SQLite3::Database.new(":memory:")
db.execute("create virtual table docs using fts5(title, body)")
db.execute("insert into docs values ('word', 'word'),('word', NULL)")
rows = db.execute("select highlight(docs,1,'<b>','</b>') from docs where docs match 'word' order by rowid")
p [SQLite3::SQLITE_VERSION,rows]
raise unless rows==[["<b>word</b>"],[nil]]
schema = ' create_virtual_table "docs", "fts5", ["title", "body"]'
src = <<~'SOURCE'
  def find(words)
    if words
      text = docs.pick(Arel.sql("highlight(docs,1,'<b>','</b>')"))
      text ? collect_terms(text) : []
    else
      []
    end
  end
SOURCE
def parse(src)
  tree = Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.first
end
raise unless FtsPick.route(parse(src),schema)
raise if FtsPick.route(parse(src.sub("text ?","words ?")),schema)
raise if FtsPick.route(parse(src.sub("docs,1","docs,2")),schema)
raise if FtsPick.route(parse(src.sub("pick","pluck")),schema)
raise if FtsPick.route(parse(src.sub("collect_terms(text)","collect_terms(words)")),schema)
helper = 'def collect_terms(s); a = s.scan(/<b>(.*?)<\/b>/).flatten.uniq; a.sort_by(&:length).reverse; end'
raise unless FtsPick.capture(parse(helper))=="s"
raise if FtsPick.capture(parse(helper.sub("(.*?)","(.*?)?")))
