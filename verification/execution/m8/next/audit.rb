require_relative "current/reassigned"
require_relative "current/results"
include Sigfactory
r=Reassigned
q=r.scan("def f(a); x=1; x=2; a.each{|v|x=v}; x; end").checks.fetch(0)
[["::Integer","::Integer",true],["::String","::Integer",false],["::Integer","untyped",false],["::Integer",nil,false]].each do |middle,last,expected|
  table={}
  [q.first,*q.same,*q.again].zip(["::Integer",middle,last]).each do |loc,t|
    table[[loc.line,loc.column]]=r::LocalWrite.new("t",loc.line,loc.column,"x",t) if t
  end
  raise unless r.followed([q],table,Set.new).any? == expected
  raise if r.followed([q],table,Set[1]).any?
end
m=Results::Method.new("T","v",false,false,false,[],"Lib")
site=Results::Result.new(path:"f",line:1,owner:"T",name:"v",singleton:false,body:"::String",body_text:"x",returns:[])
raise if Results.verdict(m,[site],Set.new).first
raise unless Results.verdict(m.with(library:nil),[site],Set.new).first=="::String"
puts "reassigned 8, override 2"
