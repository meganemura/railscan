require "active_record"
require "sqlite3"
require "json"
require "open3"
raise unless ActiveRecord.version.to_s == "8.1.4.1"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:cells) { |t| t.boolean :flag, default:false }
class Cell < ActiveRecord::Base
  attr_accessor :stop
  before_save { raise ActiveRecord::Rollback if stop == :save }
  before_commit { raise ActiveRecord::Rollback if stop == :commit }
end
def encoded(v)
  return "null" if v.nil?
  raise unless v == true
  {"bool"=>{"b"=>true}}
end
requests = []
wanted = []
[nil,:save,:commit].repeated_permutation(2) do |modes|
  a,b = cells = Array.new(2) { Cell.create! }
  a.stop,b.stop = modes
  inner = []
  result = Cell.transaction do
    cells.each { |x| inner << x.update!(flag:true) }
    inner.last
  end
  save = modes.map { |mode| mode == :save ? "canceledBeforeSave" : "wrote" }
  requests << {first:save.first,last:save.last,finish:modes.include?(:commit) ? "canceledBeforeCommit" : "commit"}
  wanted << [inner.map { |v| encoded(v) },[encoded(result),cells.map { |x| x.reload.flag }]]
end
out,ok = Open3.capture2("lean","--run","Commit.lean",stdin_data:requests.map(&:to_json).join("\n")+"\n")
abort out unless ok.success?
got = out.lines.grep(/^\[/).map { JSON.parse(_1) }
raise [wanted,got].inspect unless got == wanted
puts "#{got.size} two-write traces matched (inner, outer, database)"
