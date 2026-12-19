require "sqlite3"
require "rails-html-sanitizer"
require "active_support/core_ext/string/output_safety"
san = Rails::Html::FullSanitizer.new
raise unless san.sanitize(nil).nil? && san.sanitize("<b>abc</b>") == "abc"
values = ["abc",nil]
raise unless values.shift && values.shift.nil?
db = SQLite3::Database.new(":memory:")
db.execute("CREATE VIRTUAL TABLE entries USING fts5(title,body)")
db.execute("INSERT INTO entries(title,body) VALUES (?,?)",["alpha",nil])
db.execute("INSERT INTO entries(title,body) VALUES (?,?)",["alpha","alpha beta"])
rows = db.execute("SELECT highlight(entries,1,'[',']') FROM entries WHERE entries MATCH 'alpha' ORDER BY rowid")
p rows
raise unless rows == [[nil],["[alpha] beta"]]
def sync(db,id)
  db.execute("UPDATE entries SET body=? WHERE rowid=?",["beta",id])
  db.changes.nonzero? || begin
    db.execute("INSERT INTO entries(rowid,title,body) VALUES (?,?,?)",[id,"alpha","beta"])
    db.changes.nonzero?
  end
end
[2,3].each { |id| raise unless sync(db,id) == 1 }
db.close
require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
class Article < ActiveRecord::Base; end
ActiveRecord::Base.connection.execute("CREATE TABLE articles (id INTEGER PRIMARY KEY)")
ActiveRecord::Base.connection.execute("CREATE VIRTUAL TABLE terms USING fts5(title,body)")
[1,2].each { |i| Article.create!(id:i) }
ActiveRecord::Base.connection.execute("INSERT INTO terms(title,body) VALUES ('alpha',NULL),('alpha','alpha beta')")
query = Article.joins("JOIN terms ON terms.rowid = articles.id").where("terms MATCH ?", "alpha")
value = Arel.sql("highlight(terms,1,'[',']')")
actual = [1,2].map { |id| query.where(id:id).pick(value) }
p [ActiveRecord.version.to_s,value.class,actual]
raise unless actual == [nil,"[alpha] beta"]
