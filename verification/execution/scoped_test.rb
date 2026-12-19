require_relative "lower"
require "open3"
require "active_record"
require "sqlite3"
raise unless ActiveRecord.version.to_s == "8.1.4.1"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")

class FixtureTxn
  def transaction(&block) = ActiveRecord::Base.transaction(&block)
  def rollback! = raise ActiveRecord::Rollback
end

def encode(v)
  case v
  when nil then "null"
  when Integer then {"num"=>{"i"=>v}}
  when String then {"str"=>{"s"=>v}}
  else raise
  end
end

def probe(bodies)
  out,status = Open3.capture2("lean","--run","Scoped.lean",stdin_data:bodies.map(&:to_json).join("\n")+"\n")
  raise out unless status.success?
  rows=out.lines.reject { |l| l.start_with?("'Scoped.") }.map { |l| JSON.parse(l) }
  raise unless rows.size == bodies.size
  rows
end

examples = [
  "transaction { a = 1; a }",
  "transaction { a = 1; b = a; @seen = b; rollback! }",
  "transaction { a = 2; next a }",
  "transaction { a = 2; break a }",
  "transaction { a = 3; return a }",
  'transaction { a = 4; @seen = a; raise "bad" }',
  "transaction { a = 5; x = a; rollback! }",
  "transaction { a = 6; begin; rollback!; ensure; @seen = a; end }"
]
sources = examples.map { |b| "def run(x); #{b}; end" }
controls = ["def run(x); other { a=1 }; end","def run(x); transaction(x) { a=1 }; end",
            "def run(x); transaction { |arg| a=arg }; end"]
trees = (sources+controls).map do |src|
  p = Prism.parse(src)
  raise src unless p.success?
  Lower.new(Digest::SHA256.hexdigest(src)).expr(p.value.statements.body.first.body)
end
rows = probe(trees)
raise unless rows.last(controls.size).all?(&:nil?)
sources.each_with_index do |src,i|
  klass = Class.new(FixtureTxn)
  klass.class_eval(src)
  o = klass.new
  answer = begin
    {"normal"=>{"v"=>encode(o.run(3))}}
  rescue RuntimeError => e
    {"raised"=>{"e"=>encode(e.message)}}
  end
  names,(observed,(heap,locals)) = rows[i]
  actual = o.instance_variables.to_h { |n| [n.to_s,encode(o.instance_variable_get(n))] }
  raise [i,rows[i],answer].inspect unless answer == observed && heap.to_h == actual &&
    names == (i==1 ? %w[a b] : %w[a]) && locals.to_h == {"x"=>encode(i==6 ? 5 : 3)}
end
puts "#{examples.size} transaction checks, #{controls.size} rejections"
ARGV.each do |file|
  # Selection only, without claiming app dispatch.
  candidates = JSON.parse(File.read(file)).filter_map { |r| r["ir"] if r["sites"]&.any? { |k| k.include?(":transaction:") } }
  puts probe(candidates).compact.map { |r| r.first.size }.tally
end
