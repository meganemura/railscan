require_relative "callback_collection"
require_relative "attribute_super"
def parse(s)
  t=Prism.parse(s)
  raise unless t.success?
  t.value.statements.body.first
end
def scan(s)
  n=parse(s)
  idx={}
  AssociationGuard.nodes(n,Prism::CallNode).each do |c|
    idx[[*AssociationGuard.span(c),"new"]]=[{"candidates"=>["::Item.new"],"hold"=>[]}] if c.name==:new
  end
  CallbackCollection.collection(n,idx)
end
ok="s.scan(/x/).map { Item.new }.compact"
raise unless scan(ok).size==1 && scan("if cond; []; else; #{ok}; end").size==1
raise if scan("if cond; other; else; #{ok}; end")
raise if scan(ok.sub("Item.new","1"))
raise if scan(ok.sub("scan","custom"))
raise if scan(ok.sub("Item.new","Other.new"))
raise unless AttributeSuper.match(parse("def body; super&.html_safe; end"))
raise if AttributeSuper.match(parse("def body; other&.html_safe; end"))
raise if AttributeSuper.match(parse("def body; super&.html_safe || 1; end"))
puts "callback collection OK"
