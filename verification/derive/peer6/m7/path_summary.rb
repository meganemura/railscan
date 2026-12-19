require_relative "break_paths"
root=ARGV.fetch(0)
def compact_tree(t)
  case t
  when "readBack" then "skip"
  when "abort" then "abort"
  else
    if t.key?("step")
      op,rest=t.fetch("step").fetch_values("op","rest")
      {seq:{p:{effect:{op:op}},q:compact_tree(rest)}}
    else
      l,r=t.fetch("branch").fetch_values("yes","no")
      {branch:{p:compact_tree(l),q:compact_tree(r)}}
    end
  end
end
raw=JSON.parse(File.read("#{root}/paths.json")).take(147)
ref=RBS::Parser.parse_signature(File.read("#{root}/probe.rbs")).last.first.members.to_h do |m|
  [m.name.to_s,m.overloads.first.method_type.type.return_type.to_s.split(" | ").sort]
end
programs=raw.map { |r| compact_tree(r.fetch("code")) }
def store_value(a)
  {effect:{op:{store:{key:"@saved",a:a}}}}
end
branch={branch:{p:store_value("number"),q:store_value("absent")}}
long=64.times.reduce("skip") { |p,_| {seq:{p:p,q:branch}} }
havoc={effect:{op:"opaque"}}
programs.concat([long,{seq:{p:long,q:havoc}},{seq:{p:havoc,q:long}}])
file="#{root}/compact.json"
File.write(file,JSON.generate(programs,max_nesting:false))
log,status=Open3.capture2e("lean","--run","#{__dir__}/PathSummary.lean",file)
raise log unless status.success?
actual=JSON.parse(log.lines.last)
raise unless actual.size==150
raise unless actual.take(147).map { |a| a&.sort }==147.times.map { |i| ref["probe#{i}"] }
p actual.last(3)
raise unless actual.last(3)==[["::Integer","nil"],nil,["::Integer","nil"]]
