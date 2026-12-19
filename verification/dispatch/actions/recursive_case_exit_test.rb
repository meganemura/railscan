require_relative "recursive_case_exit"
def parse(body)
  result=Prism.parse("def visit(x); #{body}; end")
  raise unless result.success?
  result.value.statements.body.first
end
src="return nil if skip; case x; when App::Hit; x; when App::Hop; visit(x.target); end"
raise unless RecursiveCaseExit.seed(parse(src))
["return 1 if bad; "+src,src.sub("; x;","; other;"),src.sub("visit(","other("),src.sub("; end","; else; 2; end")].each do |s|
  raise s if RecursiveCaseExit.seed(parse(s))
end
raise unless RecursiveCaseExit.wrapper(parse("visit(x); rescue StandardError; nil"))
raise if RecursiveCaseExit.wrapper(parse("visit(x); rescue StandardError; :bad"))
raise if RecursiveCaseExit.wrapper(parse("return 1 if bad; visit(x)"))
puts "recursive exits OK"
require_relative "nullable_use"
guarded="r = query; return if r&.body.blank?; r.code"
raise unless NullableUse.safe_guard(parse(guarded)).size==1
raise unless NullableUse.safe_guard(parse(guarded.sub("return","log"))).empty?
raise unless NullableUse.safe_guard(parse(guarded.sub("blank?","present?"))).empty?
raise unless NullableUse.safe_guard(parse(guarded.sub("r.code","r=nil; r.code"))).empty?
puts "nil guards OK"
