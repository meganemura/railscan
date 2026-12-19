# frozen_string_literal: true
require_relative "branch_slot_transport"
def check(src)
  q = [Prism.parse(src).value]
  q.each { q.concat(_1.compact_child_nodes) }
  pairs = q.grep(Prism::CallNode).map do |n|
    row = {"kind"=>"typed","method_decls"=>["::M##{n.name}"],"return_type"=>"::Integer"}
    [[n.location.start_offset,n.location.end_offset,n.name.to_s],row,row.dup]
  end
  BranchSlotTransport.derive(src,"outer","x",pairs)
end
s = "module M; def outer(x: {}, y: {}); if pred(y); a(x,y); else; b(y,x); end; end; def a(i,j); end; def b(k,l); end; end"
raise unless check(s).last.map { _1.take(3) } == [["a","i",0],["b","l",1]]
%w[a(x,x) a(*x) other.a(x,y) a(y,y)].each { |arm| raise if check(s.sub("a(x,y)",arm)) }
raise if check(s.sub("pred(y)","pred(x)"))
raise if check(s.sub("a(x,y)","x = y; a(x,y)"))
