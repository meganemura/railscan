class Probe
  def a(x, opts) = f(x, **opts)
  def b(x, cb) = g(x, &cb)
  def c(x) = g(x, &nil)
  def d(x) = f(x, **{})
  def h(x, *) = f(x, *)
  def k(*) = f(*)
end
