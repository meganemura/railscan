require_relative "boolean_chain"

def chain(prefix)
  src = "def check(x); #{prefix} && ActiveSupport::SecurityUtils.secure_compare(x, y); end"
  t = Prism.parse(src)
  raise unless t.success?
  BooleanChain.infer(t.value.statements.body.first,["FORMAT"])
end
raise unless chain("x.is_a?(String) && x.match?(FORMAT)")
raise unless chain("x.present?")
raise if chain("x")
raise if chain("x&.present?")
raise if chain("x.match?(FORMAT)")
raise if chain("x.is_a?(String) && x.match?(EXTERNAL)")
raise if chain("x.is_a?(String) && y.match?(FORMAT)")
