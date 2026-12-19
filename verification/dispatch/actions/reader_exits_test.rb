require_relative "reader_exits"
def node(s)
  Prism.parse(s).value.statements.body.first
end
def check(src,expected)
  raise src unless ReaderExits.exits(node(src),[],{})==expected
end
check("if cond then x.to_sym else :ok end",["::Symbol","::Symbol"])
check("if cond then x.to_sym else other end",["::Symbol",nil])
check("1 if cond",["::Integer","nil"])
check("x&.to_i",["::Integer","nil"])
check("arg = unknown", [nil])
check("x.to_s(10)", [nil])
raise unless ReaderExits.indirect_name(node("a.public_send(:bad, 2)"))=="bad"
calls={"f"=>[["a",node('f("a")')]]}
row={"site"=>["a",nil,{"line"=>1,"column"=>0},{"line"=>1,"column"=>6},"f"],"candidates"=>["X#f"],"hold"=>[]}
raise unless ReaderExits.literal_edges("X#f",calls,[row])
[[],[row,row],[row.merge("candidates"=>["Y#f"])],[row.merge("hold"=>["open"])]].each do |rows|
  raise if ReaderExits.literal_edges("X#f",calls,rows)
end
puts "reader exits OK"
