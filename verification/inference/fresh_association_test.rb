require_relative "fresh_association"
def parse(expr)
  t = Prism.parse("def make(x, data); #{expr}; end")
  raise unless t.success?
  t.value.statements.body.first
end
f = "items.create! data.merge(target: x)"
raise unless FreshAssociation.factory(parse(f))==%w[items target]
raise if FreshAssociation.factory(parse(f.sub("create!","create")))
raise if FreshAssociation.factory(parse("items.create! data.merge(target: other)"))
p = "x.add(Note.new, title: data).note"
raise unless FreshAssociation.projection(parse(p))==%w[x add Note note]
raise if FreshAssociation.projection(parse(p.sub(".note","&.note")))
raise if FreshAssociation.projection(parse(p.sub("Note.new","data")))
raise if FreshAssociation.projection(parse("return nil if missing; "+p))
