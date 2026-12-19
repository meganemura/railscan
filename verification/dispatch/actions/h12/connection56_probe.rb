require "active_record"
require "sqlite3"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
raise unless db.is_a?(ActiveRecord::ConnectionAdapters::AbstractAdapter)
db.create_table(:notes) { |t| t.integer :rating }
raise unless db.update("update notes set rating=5") == 0
empty = db.exec_query("update notes set rating=5 returning rating")
raise unless empty.is_a?(ActiveRecord::Result) && empty.first.nil?
db.execute("insert into notes (rating) values (1), (1), (2)")
rows = db.select_rows("select rating, count(*) from notes group by rating order by rating")
raise unless rows == [[1,2],[2,1]]
result = db.select_all("select rating from notes")
raise unless result.is_a?(ActiveRecord::Result) && result.first.is_a?(Hash) && result.rows.first.is_a?(Array)
raise unless db.exec_delete("delete from notes") == 3
raise unless db.select_all("select count(*) from notes").rows == [[0]]
