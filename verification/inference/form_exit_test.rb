require_relative "form_exit"
def tail(s)
  tree = Prism.parse("def f(**opts, &); #{s}; end")
  raise unless tree.success?
  FormExit.tail(tree.value.statements.body.first)
end
raise unless tail("form_with **opts, &")
raise if tail("return 1 if other; form_with **opts, &")
raise if tail("other.form_with **opts, &")
raise if tail("form_with **opts, &; 1")
raise unless FormExit.view('<%= f(item, id: "x") do |builder| %>',:f)=={"id"=>"::String"}
raise if FormExit.view('<%= f(item, **opts) do |builder| %>',:f)
raise if FormExit.view('<%= f(item, id: unknown) do |builder| %>',:f)
