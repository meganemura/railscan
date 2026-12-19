# frozen_string_literal: true
require_relative "replacement_slice"
def infer(body)
  parsed = Prism.parse("def foo(flag); x = [1].each { break }; #{body}; x; end")
  raise unless parsed.success?
  ReplacementSlice.derive(parsed.value.statements.body.first)
end
raise unless infer("t = 2; x = t")[:type] == "::Integer"
raise unless infer("t = [1,2]; y = t; x = y")[:type] == "::Array[::Integer]"
raise unless infer("t = :s; x = t; t = 9")[:type] == "::Symbol"
["t = x; x = t","t = :s; x = t if flag","t = :s; return x if flag; x = t",
 "t = :s; x = t; other", "t = external; x = t","t = :s; x = t; [1].each { x = nil }"].each do |body|
  raise body if infer(body)
end
