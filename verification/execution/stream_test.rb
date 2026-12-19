require_relative "lower"
require "open3"
gem "sqlite3","2.10.2"
require "sqlite3"

class StreamLower < Lower
  def initialize(sha, site)
    super(sha)
    @stream_site = site
  end
  def call(node)
    result = super
    ir = result.fetch(:node)
    if ir[:op] == "each" && ir[:arg] == @stream_site
      ir[:op] = "sendBlock"
    end
    result
  end
end

db = SQLite3::Database.new(":memory:")
file,line = db.method(:execute).source_location
bytes = File.binread(file)
sha = Digest::SHA256.hexdigest(bytes)
tree = Prism.parse(bytes)
raise unless tree.success?
defs = []
Inventory.walk(tree.value) { |d,*| defs << d if d.name == :execute && d.location.start_line == line }
raise unless defs.one?
body = defs.first.body
old = Lower.new(sha)
original = old.expr(body)
raise unless old.sites.map { |k| k.split(":")[-2] } == %w[prepare bind_params build_result_set each yield_node to_a freeze]
fresh = StreamLower.new(sha,old.sites.fetch(3))
revised = fresh.expr(body)
raise unless fresh.sites == old.sites && original != revised
raise unless StreamLower.new(sha,"stale").expr(body) == original
data = [original,revised].map { |t| JSON.generate(tree:t,keys:old.sites)+"\n" }.join
out,status = Open3.capture2("lean","--run","StreamFixture.lean",stdin_data:data)
abort out unless status.success?
before,after = out.lines.map { |l| JSON.parse(l) }.each_slice(9).to_a
raise unless after && after.size == 9
def encode(rows)
  {"array"=>{"vs"=>rows.map { |row| {"array"=>{"vs"=>row.map { |i| {"num"=>{"i"=>i}} }}} }}}
end
yes = {"bool"=>{"b"=>true}}
statements = []
trace = TracePoint.new(:return) do |tp|
  next unless tp.method_id == :bind_params && tp.self.is_a?(SQLite3::Statement)
  raise unless tp.return_value == []
  statements << tp.self
end
trace.enable
ok = 0
["select 0 where 0","select 0","select 0 union all select 1"].each_with_index do |sql,i|
  rows = db.execute(sql)
  raise unless rows.frozen? && rows == i.times.map { |x| [x] }
  array = [{"normal"=>{"v"=>encode(rows)}},[[],[yes,yes]]]
  raise [array,after[i*3]].inspect unless before[i*3] == array && after[i*3] == array
  seen = []
  value = db.execute(sql) { |row| seen << row; true }
  raise unless value.instance_of?(SQLite3::ResultSet) && value.closed? && seen == rows
  each = [{"normal"=>{"v"=>{"obj"=>{"id"=>3}}}},[encode(seen).dig("array","vs"),[yes,"null"]]]
  raise unless before[i*3+1].first == "unknown" && after[i*3+1] == each
  escaped = db.execute(sql) { break 7 }
  if i.zero?
    raise unless escaped.closed? && after[i*3+2] == each
  else
    raise unless escaped == 7 && after[i*3+2].first == "unknown"
  end
  ok += 2
end
trace.disable
raise unless statements.size == 9 && statements.all?(&:closed?)
db.close
puts "Array + iteration #{ok}/6, original iteration unknown 3, empty escape matched, 2 breaks unknown"
