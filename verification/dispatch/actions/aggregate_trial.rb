require "sqlite3"
require "json"
require "pathname"
db=SQLite3::Database.new(":memory:")
db.execute("create table input(id integer, flags integer)")
db.execute("insert into input values(1, 5),(2, 0)")
values=db.get_first_row("select sum(flags), count(distinct if(flags>0,id,null)), sum(flags)/count(id), 100.0/count(id), sum(flags)/0 from input")
raise unless values==[5,1,2,50.0,nil]
begin
  db.get_first_value("select stddev(flags) from input")
  status=:supported
rescue SQLite3::SQLException
  status=:unsupported
end
result={1=>{sigma:nil}}
raise if JSON.parse(JSON.generate(result))==result
raise unless Pathname===Pathname.new("assets").join("icon")
p [SQLite3::SQLITE_VERSION,status,values]
