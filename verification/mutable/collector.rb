# frozen_string_literal: true

require "action_dispatch"
require "prism"

# Closed literal grammar. No interpolation, unknown receivers, conditionals
# or extra statements. Render back to the original bytes before use.
VALUES = { '"ok"' => ".fresh true", "false" => ".falsity", "nil" => ".null", ":bad" => ".outside" }.freeze
ACTIONS = {
  "" => [], ".pop" => [".pop 1"], ".clear" => [".replace []"],
  ' << "ok"' => [".push (.fresh true)"], " << :bad" => [".push .outside"],
  '.replace(["ok"])' => [".replace [.fresh true]"], ".pop(0)" => [".pop 0"]
}.freeze

def lower(src)
  tree = Prism.parse(src)
  return unless tree.success?
  d = tree.value.statements.body.first
  return unless d.is_a?(Prism::DefNode) && d.name == :each && !d.parameters && d.body
  lines = d.body.body.map(&:slice)
  return unless src == "def each; #{lines.join('; ')}; end"
  lines.pop if lines.last == "nil"
  rows = lines.map do |line|
    m = /\A(@result = )?yield\(("ok"|false|nil|:bad)\)(.*)\z/.match(line)
    return unless m && ACTIONS.key?(m[3]) && (!m[1] || m[3].empty?)
    "⟨#{VALUES.fetch(m[2])},[#{ACTIONS.fetch(m[3]).join(',')}],#{!m[1].nil?}⟩"
  end
  "[#{rows.join(',')}]"
end

def tags(a)
  "[" + a.map { |x| { String => ".token", FalseClass => ".falseValue",
    NilClass => ".nilValue", Symbol => ".external" }.fetch(x.class) }.join(",") + "]"
end

file, line = ActionDispatch::Response.instance_method(:body_parts).source_location
nodes = [Prism.parse_file(file).value]
nodes.each { |n| nodes.concat(n.compact_child_nodes) }
body = nodes.grep(Prism::DefNode).select { |n| n.name == :body_parts && n.location.start_line == line }
raise "body changed" unless body.one? && body.first.slice == "def body_parts\n      parts = []\n      @stream.each { |x| parts << x }\n      parts\n    end"
warn "#{file}:#{line}"

puts "import Collector\nopen Mutable Mutable.Collector Observer"
counts = Hash.new(0)
lines = VALUES.keys.product(ACTIONS.keys).map { |v,s| "yield(#{v})#{s}" }
lines += VALUES.keys.map { |v| "@result = yield(#{v})" }
sources = lines.product(["", '; yield("ok")', '; yield(false).replace(["ok"])']).map do |first,second|
  "def each; #{first}#{second}; nil; end"
end
sources += ['def each; yield("ok"); end', 'def each; nil; end']
sources.each do |source|
  ds = lower(source) or raise source
  stream = Class.new { class_eval(source) }.new
  response = ActionDispatch::Response.new(200, {}, stream)
  a = response.body_parts
  before = a.dup
  saved = stream.instance_variable_get(:@result)
  raise "identity" if saved && !saved.equal?(a)
  saved&.push(:later)
  ok = !a.empty? && a.all?(String)
  counts[ok] += 1
  counts[:late] += 1 if saved && !before.empty? && before.all?(String)
  counts[:repaired] += 1 if ok && !source.start_with?('def each; yield("ok")')
  effect = saved ? "[.push .outside]" : "[]"
  puts "example : parts #{ds} = #{tags(before)} ∧ batch #{effect} (parts #{ds}) = #{tags(a)} ∧ " \
       "certify true #{ds} = #{ok} ∧ certify false #{ds} = false := by decide +kernel"
end
['def each(&cb); @cb=cb; cb.call("ok"); end', 'def each; yield("ok"); hook; end',
 'def each; yield("#{mutate}"); end', 'def each; yield("ok") if flag; end'].each do |source|
  raise "unexpected lowering" if lower(source)
end
warn counts.inspect
