require_relative "alias_graph"
prior,final,mutant,out=ARGV
expected,read=JSON.parse(pin("#{final}/shared/effective.json","ec05a6a9850b69d13631fec4fd3b32f8caf13daa9b1a4ed0d11e3879cd437ff9"))
raise unless expected==read && read.size==613
rows=read.map do |e|
  site,origin=JSON.parse(e["key"])
  _,owner,singleton,name=JSON.parse(site)
  {key:JSON.generate([site,owner,singleton=="true",name,origin]),branches:e["branches"]}
end
original,before,after=[prior,final,mutant].map do |root|
  l=RBS::EnvironmentLoader.new
  %w[logger forwardable tempfile].each{|k|l.add(library:k)}
  l.add(path:Pathname("#{root}/sig"))
  b=RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(l).resolve_type_names)
  alias_snapshot(b,rows)
end
Dir.mkdir(out)
file="#{out}/pairs.json"
File.write(file,JSON.generate(original.zip(before)+before.zip(after)))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/AliasGraph.lean",file)
raise log unless ok.success?
flags=JSON.parse(log.lines.last)
raise unless flags.size==1226 && flags.first(613).all?
invalid=before.zip(flags.drop(613)).filter_map{|g,pass|g[:site] unless pass}
name="::oauth_json_value"
direct=before.filter_map{|g|g[:site] if g[:roots].include?(name)}
reach=before.filter_map{|g|g[:site] if g[:nodes].any?{|n|n[:name]==name}}
raise unless invalid==reach
File.write("#{out}/cut.json",JSON.generate({direct:direct,indirect:reach-direct}))
p [before.count{|g|g[:roots].any?},before.flat_map{|g|g[:nodes]}.uniq.size,direct.size,(reach-direct).size]
