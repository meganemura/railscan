require_relative "rescue_scope"
cases={
 "begin; hit; rescue; end"=>true,
 "begin; -> { hit }; rescue; end"=>false,
 "begin; later { hit }; rescue; end"=>false,
 "begin; def later; hit; end; rescue; end"=>false,
 "begin; ok; rescue; hit; end"=>false,
 "begin; ok; rescue; else; hit; end"=>false,
 "begin; hit; rescue; ensure; other; end"=>false,
 "begin; hit; rescue ArgumentError; end"=>false,
 "begin; hit; rescue; raise; end"=>false,
 "begin; if test; hit; end; rescue; end"=>true
}
cases.each do |src,expected|
  doc=Prism.parse(src)
  raise src unless doc.success?
  results=[]
  RescueScope.walk(doc.value){|n,_,h|results<<!!h if n.name==:hit}
  raise src unless results==[expected]
end
def later
  begin
    ->{nil.attributes}
  rescue
  end
end
begin
  later.call
  raise
rescue NoMethodError=>e
  raise unless e.name==:attributes
end
puts "ok"
