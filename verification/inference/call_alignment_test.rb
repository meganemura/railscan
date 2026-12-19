require_relative "call_alignment"

def row(name,a,b)
  {"method_name"=>name,"start"=>{"line"=>1,"column"=>a},"end"=>{"line"=>1,"column"=>b}}
end
src = 'x.map { |v| v }'
short = row("map",0,5)
full = row("map",0,src.length)
pairs,l,r = CallAlignment.align(src,[short],[full])
raise unless pairs.size == 1 && l.empty? && r.empty?
pairs,l,r = CallAlignment.align(src,[short,short],[full])
raise unless pairs.empty? && l.size == 2 && r.size == 1
raise unless CallAlignment.align(src,[row("map",0,6)],[full]).first.empty?
src = "o.x += 1"
rows = [row("x",0,3),row("x=",0,3),row("+",7,8)]
raise unless CallAlignment.align(src,rows,rows.reverse).first.map { _1.first.last }.sort == %w[operator read write]
src = "o.x ||= 1"
rows = [row("x",0,3),row("x=",0,9)]
raise unless CallAlignment.align(src,rows,rows).first.size == 2
raise unless CallAlignment.align("defined? x.y",[row("y",9,12)],[])[1].size == 1
puts "call alignment OK"
