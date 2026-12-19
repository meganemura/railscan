# MRI is a differential oracle only for generated terminating inputs.
require_relative "cases"

def infer(text)
  Flow::Program.new(text).analyze
end

def observe(text, values)
  scope = Module.new
  scope.module_eval(text)
  obj = scope::Chain.new
  hits = []
  trace = TracePoint.new(:call) do |t|
    next unless t.self.equal?(obj) && t.method_id == :visit
    hits << "::#{t.binding.local_variable_get(:item).class}"
  end
  trace.enable { values.each { obj.start(_1) } }
  hits.uniq.sort
end

# Compare all small branch tables, including two uses of one external input.
atoms = %w[true false other nil]
arms = ['1', '"tea"'].product(atoms).map { |value, flag| "carry(#{value}, #{flag})" }
count = 0
arms.product(arms).each do |a, b|
  src = Cases.chain("if other; #{a}; else; #{b}; end")
  actual = infer(src).fetch(:conditional_types).fetch(:visit, []).sort
  raise src unless actual == observe(src, [nil, false, true, 0, ""])
  count += 1
end
src = Cases::CASES[:unseen]
raise unless observe(src, [false]) == ["::Integer"] &&
  infer(src)[:conditional_types][:visit].sort == ["::Integer", "::String"]
narrow = Cases::CASES[:narrow]
invalid = [
  narrow.sub("class Chain", "class Chain < Parent"),
  narrow.sub("private", "private; alias_method :old, :start"),
  narrow.sub("private", "private; def visit(item); end"),
  narrow.sub("private", "private; prepend M"),
  narrow.sub("private", "private; using M"),
  narrow.sub("private", "private; define_method(:visit) {}"),
  narrow.sub("private", "private; def self.visit(x); end"),
  narrow.sub("visit(payload)", "send(:visit, payload)"),
  narrow.sub("visit(payload)", "yield(payload)"),
  narrow.sub("if again", "if unknown"),
  narrow.sub("payload, again", "payload, again = true"),
  narrow.sub("visit(payload)", "other.visit(payload)"),
  narrow.sub("if again", "if (again = true)"),
  narrow.sub("visit(payload)", "visit(*payload)"),
  narrow.sub("visit(payload)", "visit(payload) {}"),
  narrow.sub("visit(payload)", "super(payload)"),
  narrow.sub("visit(payload)", "binding.local_variable_set(:again,true)"),
  narrow + "class Child < Chain; end"
]
invalid.each do |text|
  begin
    infer(text)
  rescue Flow::Unknown
    next
  end
  raise text
end
# Show why the sealed-entry assumption is necessary even with private methods.
scope = Module.new
scope.module_eval(narrow)
child = Class.new(scope::Chain) do
  private
  def carry(payload, flag)
    visit(payload) if String === payload
    payload
  end
  def visit(item) = (@seen ||= []) << item
end
obj = child.new
obj.start(false)
raise unless obj.instance_variable_get(:@seen) == ["tea", 1]
puts "#{count} tables, #{invalid.size} refusals, unobserved branch retained, open-world counterexample"
