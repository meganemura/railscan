require_relative "lower"
require "open3"
gem "sqlite3","2.10.2"
require "sqlite3"

# A normalized callback and cleanup fragment. This is not the gem body.
data = ["break 7",'raise "callback"'].map do |term|
  code = "proc do; begin; #{term}; ensure; close; end; end"
  parsed = Prism.parse(code)
  raise unless parsed.success?
  ir = Lower.new(Digest::SHA256.hexdigest(code)).expr(parsed.value.statements.body.first.block.body)
  JSON.generate(ir)+"\n"
end
out,status = Open3.capture2("lean","--run","CheckCleanup.lean",stdin_data:data.join)
abort out unless status.success?
actual = out.lines.map { |line| JSON.parse(line) }
db = SQLite3::Database.new(":memory:")
expected = [:break,:raise].product([false,true]).map do |kind,fail_close|
  statements = []
  hook = TracePoint.new(:return) do |tp|
    next unless tp.method_id == :bind_params && tp.self.is_a?(SQLite3::Statement)
    statements << tp.self
    if fail_close
      tp.self.define_singleton_method(:close) do
        super()
        raise "cleanup"
      end
    end
  end
  result = begin
    x = hook.enable do
      db.execute("select 0 union all select 1") do
        break 7 if kind == :break
        raise "callback"
      end
    end
    raise "wrong result" unless x == 7
    "break"
  rescue RuntimeError => e
    e.message
  end
  raise unless statements.size == 1 && statements.first.closed?
  [result,{"bool"=>{"b"=>true}}]
end
db.close
raise [expected,actual].inspect unless actual == expected && expected.map(&:first) == %w[break cleanup callback cleanup]
puts "Normalized callback/cleanup fragment 4/4 including two controlled close failures"
