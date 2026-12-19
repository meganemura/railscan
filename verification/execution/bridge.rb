require "prism"
require "json"
require "open3"

def code(node)
  case node
  when Prism::ParenthesesNode then return code(node.body)
  when Prism::StatementsNode
    return code(node.body.first) if node.body.size == 1
  when Prism::AndNode, Prism::OrNode
    op = node.is_a?(Prism::AndNode) ? "both" : "either"
    return {op => {lhs: code(node.left), rhs: code(node.right)}}
  when Prism::InstanceVariableWriteNode
    return {put: {value: code(node.value)}} if node.name == :@record
  when Prism::IfNode
    if node.subsequent.is_a?(Prism::ElseNode)
      return {choose: {test: code(node.predicate), yes: code(node.statements), no: code(node.subsequent.statements)}}
    end
  when Prism::CallNode
    if node.safe_navigation? && node.name == :nil? && !node.arguments && !node.block
      return {safe: {recv: code(node.receiver)}}
    end
    return "read" if node.slice == "record"
    return "fail" if node.slice == "raise()"
  when Prism::LocalVariableReadNode
    return "arg" if node.name == :x
  when Prism::TrueNode then return "yes"
  when Prism::FalseNode then return "no"
  when Prism::NilNode then return "null"
  end
  raise ArgumentError, "unsupported expression"
end

def request(src)
  tree = Prism.parse(src)
  raise ArgumentError unless tree.success?
  klass = tree.value.statements.body.first
  raise ArgumentError unless klass.is_a?(Prism::ClassNode) && klass.body.is_a?(Prism::StatementsNode)
  method = klass.body.body.last
  raise ArgumentError unless method.is_a?(Prism::DefNode)
  writer = klass.body.body[1]
  if writer.is_a?(Prism::DefNode) && writer.name == :record=
    raise ArgumentError unless writer.body.is_a?(Prism::StatementsNode) && method.body.is_a?(Prism::StatementsNode)
    call = method.body.body.last
    raise ArgumentError unless call.is_a?(Prism::CallNode) && call.arguments && call.message_loc
    site = {direct: call.name == :record=, fails: writer.body.body.last.slice == "raise()",
            offset: call.message_loc.start_offset}
    return {src: src.bytes, code: code(call.arguments.arguments.last), site: site}
  end
  {src: src.bytes, code: code(method.body)}
end

def observe(src)
  scope = Module.new
  scope.module_eval(src)
  klass = scope.const_get(:Box, false)
  empty = +""
  arg = Object.new
  tag = lambda do |v|
    return "id1" if v.equal?(empty)
    return "id2" if v.equal?(arg)
    {nil => "nil", true => "true", false => "false", 0 => "id0"}.fetch(v)
  end
  [:unset, nil, false, true, 0, empty].map do |initial|
    obj = klass.new
    obj.instance_variable_set(:@record, initial) unless initial == :unset
    out = begin
      tag.call(obj.run(arg))
    rescue RuntimeError
      "RuntimeError"
    end
    after = obj.instance_variable_defined?(:@record) ? tag.call(obj.instance_variable_get(:@record)) : "unset"
    [out, after]
  end
end

def program(expr)
  "class Box\n  attr_reader :record\n  def run(x) = #{expr}\nend\n"
end

sources = ARGV.map { |file| File.binread(file) }
negative = []
if sources.empty?
  atoms = %w[record x true false nil raise()] + ["(@record = x)", "(@record = nil)"]
  expressions = atoms + atoms.product(%w[&& ||], atoms).map { |a, op, b| "(#{a} #{op} #{b})" }
  expressions += ["((@record = x) && raise())", "(record || (@record = raise()))",
                  "((@record = false) || record)", "(@record = (record && x))"]
  expressions += atoms.map { |a| "(#{a}&.nil?)" }
  expressions += atoms.product(atoms).map { |a, b| "(#{a} ? #{b} : raise())" }
  sources = expressions.map { |e| program(e) }
  writers = ["false", "raise()"].product([true, false], atoms + ["((@record = x) && raise())"]).map do |tail, direct, rhs|
    call = direct ? "self.record = #{rhs}" : "public_send(:record=, #{rhs})"
    program(call).sub("  def run", "  def record=(v)\n    @record = v\n    #{tail}\n  end\n  def run")
  end
  sources.concat(writers)
  ["foo", "record&.foo", "(false && foo)", "(@other = x)", "1", "x; x"].each do |expr|
    begin
      request(program(expr))
      abort "accepted #{expr}"
    rescue ArgumentError
      next
    end
  end
  sample = request(writers.first)
  site = sample.fetch(:site)
  negative = [sample.merge(site: site.merge(offset: site[:offset] + 1)),
              sample.merge(site: site.merge(direct: false)),
              sample.merge(site: site.merge(fails: true)),
              request(writers.first.sub("@record = v", "@record = nil")),
              request(program("record")).merge(code: "arg"),
              request(program("record") + "nil\n"),
              request(program("record").sub(":record", ":other")),
              request(program("record")).merge(code: "unknown")]
end

requests = sources.map { |src| request(src) }
input = (requests + negative).map { |q| JSON.generate(q) + "\n" }.join
out, status = Open3.capture2("lean", "--run", "Bridge.lean", stdin_data: input)
abort out unless status.success?
rows = out.lines.map { |line| JSON.parse(line) }
abort "protocol error" unless rows.size == requests.size + negative.size
abort "accepted mutation" unless rows.drop(requests.size).all?(&:nil?)
sources.each_with_index do |src, i|
  expected = rows.fetch(i) or abort "unsupported source"
  actual = observe(src)
  abort "#{src.inspect} #{expected.inspect} != #{actual.inspect}" unless expected == actual
  puts JSON.generate(requests[i].merge(results: actual)) unless ARGV.empty?
end
puts "#{sources.size * 6} comparisons matched"
