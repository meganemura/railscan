require_relative "lower"
require "open3"

class Example
  Record = 7
  def test(x) = x
  def literal(x) = x.inspect
  attr_reader :record
  def identity(x) = x
  def pick(x:) = x
  class Rollback < StandardError; end
  def rollback! = raise Rollback
  def transaction
    yield
  rescue Rollback
    nil
  end
  def record=(v)
    @record = v
    false
  end
  def []=(k,v)
    @record = v
    false
  end
end

def encode(x)
  case x
  when nil then "null"
  when true, false then {bool: {b: x}}
  when String then {str: {s: x}}
  when Symbol then {sym: {s: x.to_s}}
  when Integer then {num: {i: x}}
  when Array then {array: {vs: x.map { |a| encode(a) }}}
  when Hash then {hash: {keyword: false,entries: x.flat_map { |k,v| [encode(k),encode(v)] }}}
  when Example then {obj: {id: 0}}
  else raise ArgumentError
  end
end

def observe(src)
  klass = Class.new(Example)
  klass.class_eval(src)
  [nil,false,true,0,"",7].map do |x|
    obj = klass.new
    result = begin
      {normal: {v: encode(obj.test(x) { |v| v })}}
    rescue RuntimeError => e
      {raised: {e: encode(e.message)}}
    end
    [result, obj.instance_variable_defined?(:@record) ? encode(obj.record) : nil]
  end
end

examples = [
  "super", "super(x)", "yield x", "literal(1..3)", "literal(/hello/i)", "literal(1.25)",
  %q{raise "dynamic #{x}"}, %q{x&.collect { it } if x.nil?},
  %q{[false,x].find { it }}, %q{[nil,x].any? { it }}, %q{x.then { it }},
  %q{[nil,x].collect { |a| z = a; next z }}, %q{[nil,x].collect(&:nil?)},
  '-12', '20', '0xff', '1_000_000', '0b1010',
  '[nil,x,false].map(&:nil?)','[1,x].map { |a| next false if a; 5 }',
  '[x].map { |v| break v }','[nil,x].select { |v| v }','[x,false].filter { |v| v }',
  '[x,0].reject { |v| v }','x.tap { |v| @record = v; next 4 }','x.tap { break 7 }',
  '[1,x].map { |a| [a].each { |v| next 3 }; next a }',
  '[1,x].map { |a| @record = a; raise "stop" unless a; a }',
  'transaction { @record = x; rollback! }',
  'self.record = x', 'self[1] = x', 'self&.record = x', 'x&.nil?',
  'a = 7; [x].each { |a| @record = a }; a',
  'a = nil; [x].each { |y| a = y }; a',
  'transaction { [x].each { |y| next 1 }; next x }',
  'transaction { break x }; 4', 'a = x; {a:}', 'x && (return x)',
  'x', 'self', 'Record', 'identity(x)', 'self.identity(x)', 'pick(x: x)', 'x&.nil?',
  'a = x; a ||= 7; a', 'a = x; a &&= 7; a', '@record ||= x; @record &&= 7; record',
  'if x; @record = 2; elsif x.nil?; 3; else; 4; end', 'unless x; 1; else; 2; end',
  'case x; when 7, false; 2; when nil; 3; else; x; end',
  'return x if x; @record = 5', 'return unless x; x', '"value=#{x}"',
  '[x, :k, nil, true, false, 0, ""]', '{a: x, "b" => 1}', 'identity(@record = x)',
  '[(@record = x), record, (@record = false), record]',
  '[1,2].each { |y| next if x; @record = y }',
  '[1,2].each { |y| break x if y; @record = y }',
  'transaction { next x; @record = 2 }',
  'transaction { [1,2].each { |y| next if x; @record = y }; 7 }',
  'transaction { [1,2].each { |y| break 5 }; next 7 }',
  'transaction { return x }; @record = 7',
  'begin; @record = x; raise "bad"; ensure; @record = 7; end',
  'begin; raise "bad" if x; 1; rescue; @record = x; ensure; @record ||= 7; end',
  'begin; return x; ensure; @record = 1; end',
  'begin; raise "lost"; ensure; return x; end',
  'x || (@record = false)', 'x && (@record = nil)', 'x ? 1 : 2'
]
bad = ['unknown_call(x)', 'begin; unknown_call(x); rescue; 2; end']
sources = (examples + bad).map { |s| "def test(x); #{s}; end" }
requests = sources.map do |src|
  p = Prism.parse(src)
  abort src unless p.success?
  Lower.new(Digest::SHA256.hexdigest(src)).expr(p.value.statements.body.first.body)
end
out,status = Open3.capture2("lean","--run","Probe.lean",stdin_data: requests.map(&:to_json).join("\n")+"\n")
abort out unless status.success?
rows = out.lines.map { |l| JSON.parse(l) }
abort "row count" unless rows.size == sources.size
sources.each_with_index do |src,i|
  if i >= examples.size
    abort src unless rows[i].all? { |o,_| o == "unknown" }
    next
  end
  want = JSON.parse(observe(src).to_json)
  abort "#{src} #{rows[i]} != #{want}" unless rows[i] == want
end
puts "#{6 * examples.size} MRI comparisons, #{6 * bad.size} missing dispatch refusals"
