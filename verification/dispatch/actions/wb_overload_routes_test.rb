script=File.join(__dir__,"wb_overload_routes.rb")
load script
row={"decl"=>"::Example#where","signatures"=>[[nil,nil,nil,%w[::Example::_WhereChain ::Example::ActiveRecord_Relation]]]}
{"where()"=>:hold,"where(**opts)"=>:hold,"where(a: nil)"=>:nonempty_keywords,
 "where(a: nil, **opts)"=>:nonempty_keywords,"where({})"=>:hold}.each do |code,expected|
  n=Prism.parse(code).value.statements.body.first
  raise unless classify(row,n).first==expected
end
rows=JSON.parse(File.read(ARGV.last)).fetch("rows")
raise unless rows.map { _1["decision"].first }.tally=={"route_only"=>8,"hold"=>3,"nonempty_keywords"=>8}
rows.each do |r|
  status,candidates=r.fetch("decision")
  if status=="nonempty_keywords"
    raise unless candidates==[r["result"]]
  else
    raise unless candidates.size>=2
  end
end
