class Probe
  def a(x, opts) = f(x, **opts)
  def b(x, cb) = g(x, &cb)
  def c(x) = g(1, &nil)
  def d(x) = f(1, **{})
  def h(x, *) = f(x, *)
  def k(*) = f(*)
  def literal = f(1, **{})
  def block_pass(cb) = g(1, &cb)
  def pos(xs) = f(1, *xs)
  def keys(opts) = f(1, **opts)
end
