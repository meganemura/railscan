require_relative "memo_scope"

def parse(src)
  tree = Prism.parse("def f; #{src}; end")
  raise src unless tree.success?
  tree.value.statements.body.first
end

def memo(src,extra=false)
  fn = parse(src)
  write = fn.breadth_first_search { Prism::InstanceVariableWriteNode === _1 }
  MemoScope.memo(fn,{:@item=>extra ? [write,write] : [write]})
end
source = "unless defined?(@item); @item = Item.lookup(key); end; @item"
raise unless memo(source).first == :@item
raise if memo(source,true) || memo(source.sub("defined?(@item)","@item")) || memo(source.sub("@item =", "@other ="))
raise if memo(source.sub("end;", "else; return 1; end;"))
query = "if valid; joins(:link).merge(other).find_by(id: id); end"
raise unless MemoScope.guarded_query(parse(query)) == [:joins,:merge]
raise if MemoScope.guarded_query(parse(query.sub("joins","custom")))
raise if MemoScope.guarded_query(parse(query.sub("end","else; 1; end")))
choice = "if x = left; x if x.valid?; else; right; end"
raise unless MemoScope.select(parse(choice),{left:true,right:true}) == [:left,:right]
raise if MemoScope.select(parse(choice),{left:true})
raise if MemoScope.select(parse(choice.sub("x.valid?","(x = other)")),{left:true,right:true})
puts "memo and filter tests passed"
