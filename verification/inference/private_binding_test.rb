require_relative "private_binding"

def infer(body, type="::Item", decl=type)
  f = Prism.parse("def apply; #{body}; end").value.statements.body.first
  calls = {}
  f.breadth_first_search do |n|
    if Prism::CallNode === n
      key = [n.location.start_offset,n.location.end_offset,n.name.to_s]
      calls[key] = n.name==:build ? ["::Item.build",type] : ["::Host#commit?","bool"]
    end
    false
  end
  PrivateBinding.edge(f,calls,{["Item","singleton","build"]=>{types:[decl],sources:["digest"]}})
end

src = "x = Item.build; if commit?(x); x; end"
raise unless infer(src).fetch(:type)=="::Item"
raise if infer(src,"::Item?") || infer(src,"::Item","untyped")
raise if infer(src.sub("if","x = nil; if")) || infer(src.sub("commit?(x)","commit?(other)"))
raise if infer(src.sub("Item.build","Item&.build")) || infer(src.sub("Item.build","Item.build { return nil }"))
