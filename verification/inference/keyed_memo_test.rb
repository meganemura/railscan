require_relative "keyed_memo"
def parse(body)
  tree = Prism.parse("def f; #{body}; end")
  raise body unless tree.success?
  tree.value.statements.body.first
end
def proof(body,extra=false)
  fn = parse(body)
  w = fn.breadth_first_search { Prism::InstanceVariableWriteNode === _1 }
  KeyedMemo.shape(fn,{:@memo=>extra ? [w,w] : [w]})
end
src = "key = [input]; prior = @memo; prior = @memo = make(key) unless prior&.source == key; prior"
raise unless proof(src)[:factory] == :make
raise if proof(src,true) || proof(src.sub("[input]","input"))
raise if proof(src.sub("make(key)","make(key) { prior = nil }"))
raise if proof(src.sub("unless","if")) || proof(src.sub("prior = @memo =","@memo ="))
raise unless KeyedMemo.projection(parse("Record.new(key, build(x)).freeze"),:rows,[:key,:rows]) == [:Record,:build]
raise if KeyedMemo.projection(parse("Record.new(*key, build(x)).freeze"),:rows,[:key,:rows])
raise if KeyedMemo.projection(parse("return other if x; Record.new(key, build(x)).freeze"),:rows,[:key,:rows])
puts "keyed memo tests OK"
types = {all:"::Array[::Entry]"}
def infer(body,types)
  KeyedMemo.consumer(parse(body),types,"Entry")
end
raise unless infer("return if skip; all.find { |x| ok(x) }",types).first == "(::Entry | nil)"
raise if infer("return 1 if skip; all.find { |x| ok(x) }",types)
raise if infer("all.find { |x| break 1 }",types)
raise if infer("all.find(other) { |x| ok(x) }",types)
raise unless infer("!lookup(x).nil?",{lookup:"(::Entry | nil)"}).first == "bool"
