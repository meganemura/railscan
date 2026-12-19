require_relative ARGV.fetch(0)
include Sigfactory
m=Parameters::Method.new("::Box","take",[Facts::Parameter.new("req","x")],["::Box"],nil,[])
c=Parameters::Call.new("t",1,"take","typed",nil,"self",["::Box#take"],[["int","::Integer"]],{},nil)
class Box
  def take(x) = x
  def splat(*values) = send(*values)
  def handle(n) = method(n).call("late")
end
raise unless Box.new.splat(:take,"late")=="late" && Box.new.handle(:take)=="late"
["send(*xs)","method(n).call('late')","send(n)"].each do |expr|
  names=Parameters.names_in("t","class Box;def f(n,*xs);#{expr};end;end")
  d=Parameters.decide_public([m],[c],names,{}).first
  puts [expr,d.type||"refused"].join(" ")
end
