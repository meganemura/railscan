require_relative "error_correlation"
def evidence(s)
  tree=Prism.parse("def run; #{s}; end")
  raise unless tree.success?
  ErrorGuard.witness(tree.value.statements.body.first)
end
src="error = if !(value = search); 'absent'; end; if error; return; end; value.id"
raise unless evidence(src)
raise if evidence(src.sub("'absent'","nil"))
raise if evidence(src.sub("return","log"))
raise if evidence(src.sub("value.id","value=nil; value.id"))
raise if evidence(src.sub("if error","if other"))
raise if evidence(src.sub("if !","if "))
puts "error correlation OK"
