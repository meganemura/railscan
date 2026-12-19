require "digest"
require "json"
def table(path)
  lines=File.readlines(path,chomp:true)
  map=lines.to_h{|line|a=line.split("\t",5);raise unless a.size==5;[a.take(4),a.last]}
  raise unless lines.size==943 && map.size==943
  map
end
before,trial,out=ARGV
a=table(before)
b=table(trial)
raise unless a.keys.sort==b.keys.sort
changed=a.keys.select{|k|a[k]!=b[k]}
raise unless changed.size==2 && changed.all?{|k|k.last=="param:options" && a[k]=="untyped" && b[k]=="bot"}
groups=a.keys.select{|k|a[k]=="untyped"}.group_by do |k|
  case k.last
  when "result" then k[2]=="initialize" ? "initializer_return" : "other_return"
  when "param:*","param:**" then "anonymous_rest"
  else changed.include?(k) ? "empty_named_rest" : "other_named_input"
  end
end
p counts=groups.transform_values(&:size)
raise unless counts.values.sum==63
File.write(out,JSON.pretty_generate({counts:,groups:,before:Digest::SHA256.file(before).hexdigest,trial:Digest::SHA256.file(trial).hexdigest}))
