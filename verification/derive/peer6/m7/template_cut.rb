require_relative "forward_catalog"
require "prism"
boot,cert,changes,out = ARGV
ts = JSON.parse(pin(boot,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
f = JSON.parse(pin(cert,"d0902207b95811fc6487bf480772950ccc0e0497e34d794baebfdbb2faa65685"))
paths = ts.map{|t|t.fetch("path")}
raise unless paths.uniq.size==100 && paths.size==100
names = f.fetch("origins").map{|o|o.fetch("name")}
raise unless names.size==34 && names.uniq==names
sites = []
missing = []
data = ts.map.with_index do |t,i|
  parents = Array(t["rendered_by"]).map{|path|paths.index(path) or raise}
  calls = []
  if (code = t["code"])
    tree = Prism.parse("def render_template\n"+code+"\nend")
    raise t["path"] unless tree.success?
    nodes = [tree.value]
    nodes.each{|n|nodes.concat(n.compact_child_nodes)}
    nodes.grep(Prism::CallNode).each do |c|
      next unless !c.receiver || Prism::SelfNode===c.receiver
      next unless (m = names.index(c.name.to_s))
      calls << m
      sites << [i,m,c.location.start_line-1,t["owners"]]
    end
  else
    missing << i
  end
  {calls:calls.uniq,parents:parents.uniq}
end
def closure(data,removed)
  trace = data.each_index.select{|i|(data[i][:calls]&removed).any?}
  trace.each{|i|data[i][:parents].each{|j|trace<<j unless trace.include?(j)}}
  trace
end
cases = []
flags = []
impacts = {}
{"local"=>"7fccce0e550ae6f811dd83aa275b4c891b81f926343d3bb449ddd04056e4ca7b",
 "shadow"=>"f2c48e726ba22021e8f75467836123ca0481962d2e5fddfe27c70365ea82f79a"}.each do |stage,sha|
  changed = JSON.parse(pin("#{changes}/#{stage}.current",sha))
  raise unless changed["rows"]==f["rows"] && changed["origins"]==f["origins"]
  lost = f["decoded"].zip(changed["decoded"],f["rows"]).filter_map do |before,after,r|
    next if before==after
    raise unless after==r["proj"]["baseline"] && before==r["proj"]["candidate"]
    r["proj"].fetch("query").fetch("methodId")
  end.uniq
  trace = closure(data,lost)
  impacts[stage] = [lost,trace]
  p [stage,lost.map{|n|names[n]},trace.map{|i|paths[i]}]
  cases << [lost,trace] << [lost,trace+[missing.first]]
  flags.concat([true,false])
  unless trace.empty?
    cases << [lost,trace.take(trace.size-1)]
    flags << false
  end
end
names.each_index do |m|
  cases << [[m],closure(data,[m])]
  flags << true
end
Dir.mkdir(out)
file = "#{out}/cases.json"
File.write(file,JSON.generate([data,cases]))
File.write("#{out}/sites.json",JSON.generate({paths:,names:,sites:,missing:,impacts:}))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/TemplateCut.lean",file)
raise log[0,400] unless ok.success? && JSON.parse(log.lines.last)==flags
p [sites.size,sites.map(&:first).uniq.size,sites.map{|s|s[1]}.uniq.size,missing.size,data.sum{|r|r[:parents].size}]
