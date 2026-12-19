require "active_support/all"
require "sqlite3"
db = SQLite3::Database.new(":memory:")
begin
  p db.execute("select stddev(x) from (select 1 as x)")
rescue SQLite3::SQLException => e
  puts e.message
end
cache = ActiveSupport::Cache::MemoryStore.new
cache.write("a",:stale)
raise unless cache.fetch("a"){ {avg: nil} } == :stale
