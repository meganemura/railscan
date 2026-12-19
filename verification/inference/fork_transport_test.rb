require_relative "fork_transport"
src = "def f(a:,b:); if ok?(b); x(a,b); else; y(a,b); end; end"
def infer(src)
  t = Prism.parse(src)
  raise unless t.success?
  ForkTransport.fork(t.value.statements.body.first)&.map(&:name)
end
raise unless infer(src)==[:x,:y]
raise if infer(src.sub("y(a,b)","y(b,a)"))
raise if infer(src.sub("x(a,b)","x(a,b + 1)"))
raise if infer(src.sub("ok?(b)","ok?(a = b)"))
raise if infer(src.sub("y(a,b)","other.y(a,b)"))
