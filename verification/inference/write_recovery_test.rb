# frozen_string_literal: true
require_relative "write_recovery"

# Compare against a two-valued collecting semantics, independently
# varying every unknown write. Keep both arms of every abstract choice.
def collect(trace,states)
  trace.each do |step|
    states = case step[:op]
    when :writeArg then [true]
    when :preserve then states
    when :unknown then [true,false]
    when :choice then step[:branches].flat_map { collect(_1,states) }.uniq
    else raise
    end
  end
  states
end
alphabet = %i[preserve unknown writeArg].map { {op:_1} }
alphabet += alphabet.product(alphabet).map { |left,right| {op: :choice,branches:[[left],[right]]} }
count = 0
(0..4).each do |n|
  alphabet.repeated_permutation(n) do |trace|
    raise unless WriteRecovery.transfer(trace) == (collect(trace,[false,true]) == [true])
    count += 1
  end
end
p count
test = lambda do |body|
  ast = Prism.parse("def f(arg); #{body}; end")
  raise unless ast.success?
  events = WriteRecovery.steps(ast.value.statements.body.first.body,:@field,:arg)
  events && WriteRecovery.transfer(events)
end
raise unless test.call("reset; @field = arg; @other = 1; 0")
raise unless test.call("if arg; @field = arg; else; reset; @field = arg; end")
raise if test.call("@field = arg; reset")
raise if test.call("reset; @field = arg if arg")
raise if test.call("arg = 1; @field = arg")
raise if test.call("@field = arg; @field = nil")
raise if test.call("begin; @field = arg; ensure; reset; end")
