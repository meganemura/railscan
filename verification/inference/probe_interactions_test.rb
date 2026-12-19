require_relative "probe_interactions"

def report(*entries)
  {"count"=>10,"unmatched_before"=>[],"unmatched_after"=>[],
   "changes"=>{"result"=>entries.map { |key,t| [key,"untyped",t] }}}
end
a = report([1,"x"],[2,"y"],[4,"x"],[5,"x"])
b = report([1,"x"],[2,"z"],[6,"y"])
c = report([1,"x"],[2,"z"],[3,"x"],[4,"y"],[6,"y"])
raise unless ProbeInteractions.compare(a,b,c) == {shared:[1],conflict:[2],joint_only:[3],changed:[4],lost:[5],right:[6]}
begin
  ProbeInteractions.compare(a,b,c.merge("count"=>9))
  raise "accepted coverage change"
rescue RuntimeError => e
  raise unless e.message=="different paired coverage"
end
