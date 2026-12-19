require_relative "assignment_fixpoint"

def solve(src)
  t = Prism.parse(src)
  raise unless t.success?
  known = {a:["::Integer","nil"],b:["true"]}
  AssignmentFixpoint.solve(t.value.statements.body,known)
  known
end
raise unless solve("def g; f || b; end; def f; a; end")[:g]==["::Integer","true"]
raise unless solve("def g; a || (b if guard); end")[:g]==["::Integer","true","nil"]
raise if solve("def g; a || outside; end")[:g]
raise if solve("def g; f; end; def f; g; end")[:g]
raise if solve("def f; return 1 if other; b; end")[:f]
jar = "cookies.signed.permanent[:k] = { value: x, httponly: true, same_site: :lax }"
raise unless solve("def f; #{jar}; end")[:f].first.include?("value: ::String")
raise if solve("def f; #{jar.sub('true','false')}; end")[:f]
raise if solve("def f; #{jar.sub('signed.','')}; end")[:f]
raise unless solve("def f; request.get? || request.head?; end")[:f]==["bool"]
raise unless solve("def f; request.get? && a; end")[:f].sort==%w[::Integer false nil]
raise unless solve("def f; b || outside; end")[:f]==["true"]
raise if solve("def f; request.head? || outside; end")[:f]
raise unless solve('def f; cookies["k#{id}"]; end')[:f]==["::String","nil"]
raise unless solve('def f; cookies.delete(:key); end')[:f]==["::String","nil"]
raise if solve('def f; cookies.signed[:key]; end')[:f]
raise if solve('def f; cookies.delete(:key, opts); end')[:f]
