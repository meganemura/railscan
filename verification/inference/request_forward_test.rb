require_relative "request_forward"
def parse(s)
  t = Prism.parse(s)
  raise unless t.success?
  t.value.statements.body.first
end
raise unless RequestForward.direct(parse("obj&.check(params[:value])"))[:conditional]
raise if RequestForward.direct(parse("obj.check(params[:value].to_s)"))
raise if RequestForward.direct(parse("params={}; obj.check(params[:value])"))
raise if RequestForward.direct(parse("obj.check(params[key])"))
def transfer(s)
  RequestForward.forward(parse("def check(x); #{s}; end"))
end
raise unless transfer("a || list.any? { compare(it,x) }")
raise if transfer("(x=1) || list.any? { compare(it,x) }")
raise if transfer("a || list.any? { compare(x,it) }")
raise if transfer("a || list.any? { x=1; compare(it,x) }")
puts "request transfer OK"
