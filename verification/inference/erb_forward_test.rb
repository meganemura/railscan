require_relative "erb_forward"
raise unless ErbForward.site("<%= nav(item) %>")==[:nav,nil,{}]
raise unless ErbForward.site("<%= nav(item, enabled: false) %>").last=={"enabled"=>"bool"}
raise if ErbForward.site("<%= nav(item, enabled: unknown) %>")
raise if ErbForward.site("<%= nav(item, **options) %>")
def forward(src)
  fn = Prism.parse("def f(enabled: true); #{src}; end").value.statements.body.first
  ErbForward.forwarded(fn,fn.body.body.last,ErbForward.defaults(fn))
end
raise unless forward('f("a", x: enabled)')=={"x"=>"bool"}
raise if forward('enabled = nil; f("a", x: enabled)')
raise if forward('f("a", **opts)')
raise if forward('f("a", x: other)')
