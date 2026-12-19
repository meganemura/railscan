require_relative "association_guard"
def method_node(body)
  parsed=Prism.parse("def self.resolve(attrs); #{body}; end")
  raise unless parsed.success?
  parsed.value.statements.body.first
end
def accepts(body)
  AssociationGuard.shape(method_node(body),"::Note")
end
normal="x=attrs[:user].notes.last; return x if x && x.ok; Note.create!(attrs)"
raise unless accepts(normal)
[normal.sub("&&","||"),normal.sub("x.ok","(x=1)"),normal.sub("return x","return nil"),
 normal.sub(".last",".last(2)"),normal.sub("Note.","Other."),normal.sub("(attrs)","([attrs])"),
 normal.sub("if x","unless x"),normal.sub(".notes","&.notes")].each { raise _1 if accepts(_1) }
raise unless AssociationGuard.exits(method_node("target(xs.map { |x| x.to_s })"))==[]
raise unless AssociationGuard.exits(method_node("return unless a; target(a)")).size==1
raise if AssociationGuard.exits(method_node("target(xs.map { return 1 })"))
raise if AssociationGuard.exits(method_node("return 'other' if a; target(a)"))
puts "association guard OK"
