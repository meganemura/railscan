require_relative "view_exit"
def exits(s)
  p=Prism.parse(s)
  raise unless p.success?
  ViewExit.exits(p.value.statements).map { Prism::CallNode===_1 ? _1.name : _1 }
end
raise unless exits("link_to(x) if active")==[:link_to,:nil]
raise unless exits("unless x; content_tag(:p,'x'); else; foo; end")==[:content_tag,:unknown]
raise unless exits("other.raw(x)")==[:unknown]
raise unless exits("capture { concat x }")==[:capture,:nil]
raise unless exits("capture")==[:unknown]
ns={"A"=>{"includes"=>["B","C"]},"B"=>{"includes"=>["A","D"]},"C"=>{"prepends"=>["D"]}}
raise unless ViewExit.paths(ns,"A","D")==[%w[A B D],%w[A C D]]
raise unless ViewExit.paths(ns,"A","E").empty?
puts "view paths OK"
