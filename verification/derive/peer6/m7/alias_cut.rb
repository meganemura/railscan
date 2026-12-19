require_relative "alias_graph"
bindings,final,out=ARGV
a,b=JSON.parse(pin("#{bindings}/graphs.json","94ddd74033767f597d92b4290a585fd584f95c2e553dc7c13c2ca9da372ad9ec"))
before,after=JSON.parse(pin("#{bindings}/joined.json","b2d20ced4f4ad651fa7b6117ca3d34f267d97c0e8ce758161f195ce06f45d217"))
raise unless [a,b].zip([before,after]).all?{|graphs,es|graphs.map{|g|g["key"]}==es.map{|e|e["key"]}}
Dir.mkdir(out)
FileUtils.cp_r("#{final}/sig",out)
file="#{out}/sig/oauth_json_value.rbs"
src=File.read(file)
raise unless src.sub!("nil | bool |","nil |")
File.write(file,src)
l=RBS::EnvironmentLoader.new
%w[logger forwardable tempfile].each{|k|l.add(library:k)}
l.add(path:Pathname("#{out}/sig"))
builder=RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(l).resolve_type_names)
mutant=alias_snapshot(builder,after.map{|e|e.transform_keys(&:to_sym)}).map{|e|JSON.parse(JSON.generate(e))}
cuts=b.flat_map{|g|g["nodes"].map{|n|n["name"]}}.uniq.to_h do |name|
  [name,b.filter_map{|g|g["site"] if g["nodes"].any?{|n|n["name"]==name}}.uniq]
end
bad=b.flat_map do |g|
  g["nodes"].map do |n|
    dropped=g.merge("nodes"=>g["nodes"]-[n])
    [dropped,dropped]
  end
end
data="#{out}/pairs.json"
File.write(data,JSON.generate(a.zip(b)+a.zip(mutant)+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/AliasGraph.lean",data)
raise log unless ok.success?
flags=JSON.parse(log.lines.last)
good,changed,missing=flags.take(a.size),flags[a.size,a.size],flags.drop(2*a.size)
raise unless good.all? && missing.none? && flags.size==a.size*2+bad.size
invalid=a.zip(changed).filter_map{|g,pass|g["site"] unless pass}.uniq
raise unless invalid==cuts.fetch("::oauth_json_value") && invalid.size==2
File.write("#{out}/cuts.json",JSON.generate(cuts))
p [cuts.transform_values(&:size),invalid,bad.size]
