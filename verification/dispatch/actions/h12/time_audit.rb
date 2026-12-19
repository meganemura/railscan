require "json"
def read(path)
  files=JSON.parse(File.read(path))["files"]
  calls=files.flat_map{|f|Array(f["calls"]).filter_map{|c|[f["path"],c["start"],c["end"],c["method_name"],c["node"]] if c["kind"]}}
  diag=files.flat_map{|f|Array(f["diagnostics"]).map{|d|[f["path"],d]}}
  [calls.tally,diag]
end
a,x=read(ARGV.fetch(0))
b,y=read(ARGV.fetch(1))
raise unless a==b
changes=x-y
raise unless changes.size==2
changes.each do |f,d|
  raise unless f=="app/models/story.rb" && [257,707].include?(d["start"]["line"])
  args=d.fetch("call").fetch("arguments")
  raise unless args==[{"node"=>"send","type"=>"untyped"}]
  args.first["type"]="(::Time | ::ActiveSupport::TimeWithZone)"
end
raise unless x.tally==y.tally
p [a.values.sum,x.size]
