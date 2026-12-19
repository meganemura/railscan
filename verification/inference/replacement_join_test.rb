# frozen_string_literal: true
require_relative "replacement_join"
def derive(body)
  parse = Prism.parse("def f(flag,other); x = [1].each { break }; #{body}; x; end")
  raise unless parse.success?
  ReplacementJoin.derive(parse.value.statements.body.first)
end
raise unless derive("if flag; x = 1; else; x = :sym; end")[:type] == "(::Integer | ::Symbol)"
raise unless derive("unless flag; return; else; x = 3; end")[:type] == "(nil | ::Integer)"
raise unless derive("if flag; x = 1; elsif other; x = 2; else; x = 3; end")[:type] == "::Integer"
raise unless derive("if flag; x = 1; end; x = nil")[:type] == "nil"
["x = 1 if flag","if flag; return x; else; x = 1; end","if flag; x = other; else; x = :sym; end",
 "x = 3; x = flag if other","x = 1; mutate","if flag; x = 1; elsif other; x = 2; end"].each do |body|
  raise body if derive(body)
end
def escape(src)
  fn = Prism.parse(src).value.statements.body.first
  ReplacementJoin.derive(fn,standard_iteration:true)
end
src = "def f(flag); x = [1].each { break }; x = 3 if flag; x; end"
proof = escape(src)
raise unless proof[:type] == "(::Integer | nil)" && proof[:escapes].one?
raise unless escape(src.sub("break","break :s"))[:type] == "(::Integer | ::Symbol)"
raise if escape(src.sub("[1]","[]")) || escape(src.sub("break","break unknown"))
raise if escape(src.sub("x = 3","x = flag"))
