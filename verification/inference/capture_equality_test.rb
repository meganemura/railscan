require_relative "capture_equality"
def infer(src,types=["::Item?"])
  tree = Prism.parse("def f(x); #{src}; end")
  raise unless tree.success?
  c = {["Host::_Record","instance","target"]=>{types:types}}
  CaptureEquality.result(tree.value.statements.body.first,"Host",c,["::Item"])&.first
end
raise unless infer("self.target == x")=="bool"
raise if infer("self.target == x",["untyped"])
raise if infer("self.target == x",["::Item?","::Unknown"])
raise if infer("self.target&.==(x)")
raise unless infer("x.to_s[/(a)/,1]")=="::String?"
raise if infer("x.to_s[0,1]")
raise if infer("x.to_s[/(a)/,x]")
