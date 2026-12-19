require_relative "memo_relation"

def parse_fn(src)
  t = Prism.parse("def f; #{src}; end")
  raise unless t.success?
  t.value.statements.body.first
end
c = {
  ["Item","singleton","active"]=>{types:["::Item::ActiveRecord_Relation"]},
  ["Item::ActiveRecord_Relation","instance","lookup"]=>{types:["::Item | nil"]},
  ["Item","singleton","lookup"]=>{types:["::Item | nil"]}
}
src = "unless defined?(@x); @x = Item.active.lookup(input); end; @x"
raise unless MemoRelation.infer(parse_fn(src),c)[1]=="::Item | nil"
raise if MemoRelation.infer(parse_fn(src.sub("defined?(@x)","defined?(@y)")),c)
c.values.last[:types] << "untyped"
raise if MemoRelation.infer(parse_fn(src),c)
env = {"a"=>"::A | nil","b"=>"::B | nil"}
src = "if x = a; x if x.keep?; else; b; end"
raise unless MemoRelation.join(parse_fn(src),env)=="::A | ::B | nil"
raise if MemoRelation.join(parse_fn(src.sub("x if","y if")),env)
raise if MemoRelation.join(parse_fn(src),env.except("b"))
