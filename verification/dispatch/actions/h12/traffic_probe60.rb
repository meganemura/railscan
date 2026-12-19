require "active_record"
require "sqlite3"
require "prism"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
tables = %w[votes comments stories]
tables.each { |table| db.create_table(table) { |t| t.timestamps } }
queries = []
Prism.parse_file("#{ARGV.fetch(0)}/app/helpers/traffic_helper.rb").value.breadth_first_search do |n|
  if Prism::CallNode === n && n.name == :select_all
    queries << n.arguments.arguments.first.parts.map do |part|
      if part.respond_to?(:unescaped)
        part.unescaped
      else
        {"#"+'{div}' => "900", "#"+'{start_at}' => "2025-01-01"}.fetch(part.slice)
      end
    end.join
  end
  false
end
check = lambda do |expected|
  range,activity = queries.map { |q| db.select_all(q).to_a }
  raise unless range.size == 1 && activity.size == 1 && activity.first.size == 1
  actual = [range.first.values,activity.first.first.second]
  p actual
  raise unless actual == expected
end
check.call([[nil,nil],0])
tables.each_with_index do |table,i|
  db.execute("insert into #{table}(created_at,updated_at) values ('2025-02-01','2025-02-01')")
  check.call([[nil,nil],1]) if i.zero?
end
check.call([[31,31],31])
raise unless db.select_all("select min(id) from votes where 0 group by created_at").to_a.empty?
raise unless db.select_value("select 9223372036854775807 * 20").is_a?(Float)
