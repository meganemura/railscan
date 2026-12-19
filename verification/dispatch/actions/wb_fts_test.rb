require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
class ProjectionProbe < ActiveRecord::Base
  self.table_name="samples"
end
ActiveRecord::Base.with_connection do |c|
  c.execute("CREATE VIRTUAL TABLE samples USING fts5(title, body)")
  c.execute("INSERT INTO samples VALUES ('hit','hit first'),('hit',NULL),('hit','other')")
  expected=["[hit] first",nil,"other",nil]
  actual=(1..4).map do |id|
    ProjectionProbe.where("samples MATCH 'hit' AND rowid = ?",id)
      .pick(Arel.sql("highlight(samples, 1, '[', ']')"))
  end
  raise actual.inspect unless actual==expected
  other=ProjectionProbe.where("rowid = 1").pick(Arel.sql("length(body)"))
  raise unless other.is_a?(Integer)
  p [ActiveRecord.version.to_s,actual,other]
end
