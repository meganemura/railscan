require_relative "forward_catalog"
facts,inputs,source,hosts,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
cs=JSON.parse(pin("#{inputs}/contracts.json","7ebf3cdc7ef0238f96e8b06a6b3ba40e3f7bf533d0366f9b14c501e74fa139bb"))
manifest=Dir.chdir(source) do
  Dir.glob(["*.rb","*.json","*/lib/*/*.rb"]).map{|p|"#{Digest::SHA256.file(p).hexdigest}  #{p}\n"}.join
end
raise unless Digest::SHA256.hexdigest(manifest)=="f6db2bfb844935ac7b0a591e0455bd7ce9deee2705613e65bb509a9ef2360014"
require File.expand_path("#{source}/bodies")
h=JSON.parse(pin(hosts,"5a1f2b7a6d69e1a28ab1ead300d6e9bf2eb510f8ccd70c57c55a5f25f582e078"))
rules=cs["contracts"].select{|x|x["name"].start_with?("activerecord/record_persistence: ")}
by_name=rules.to_h{|x|[x.fetch("typed").first.fetch("name"),x]}
methods=%w[save save! update update! toggle!]
def exactly_one(xs)
  raise xs.size.to_s unless xs.one?
  xs.first
end
files={}
bodies=methods.flat_map{|n|by_name.fetch(n)["premises"]}.uniq.map do |p|
  row=exactly_one(f["bodies"].select{|x|x["key"]==p["key"]})
  raise unless row.values_at("gem","path")==p.values_at("gem","path")
  path=p.fetch("gem")+"/"+p.fetch("path")
  defs=files[path] ||= Sigfactory::Bodies.of(File.read("#{source}/#{path}"))
  actual=exactly_one(defs.select{|x|x.key==p.fetch("key")})
  {key:p["key"],active:row.fetch("state"),recorded:row.fetch("digest"),computed:actual.digest,
   allowed:p.fetch("bodies")}
end
raise unless bodies.map{|x|x[:key]}.uniq.size==bodies.size
names=methods+%w[assign_attributes toggle]
params={"save"=>[["keyrest","**"]],"update"=>[["req","attributes"]],
        "assign_attributes"=>[["req","new_attributes"]],"toggle"=>[["req","attribute"]]}
bindings=f["models"].flat_map do |m|
  host=m.fetch("name")
  names.map do |name|
    c=by_name.fetch(name)
    rule=exactly_one(c.fetch("typed"))
    raise unless rule["owner"]=="%{model}" && !rule["public_call"] &&
      rule["by"].first==rule.fetch("answered_by")+"#"+name &&
      rule["by"].sort==c["premises"].map{|x|x["key"].delete_suffix("@0")}.sort
    row=exactly_one(f["typed_methods"].select{|x|x["owner"]==host && x["name"]==name})
    {host:,name:,answer:rule["answered_by"],expected:{gem:rule["gem"],path:rule["path"],parameters:params.fetch(name.delete_suffix("!"))},
     seen:row.slice("gem","path","parameters"),state:row["state"],kind:row["defined_as"],ahead:row.fetch("ahead").size,
     deps:c["premises"].map{|x|x["key"]}}
  end
end
candidates=h.filter_map do |x|
  name=x.fetch("key").split("#").last
  next unless methods.include?(name)
  {key:x["key"],name:,hosts:x["evidence"].map{|e|e["host"]}}
end
p [bindings.size,bodies.size,candidates.size,bodies.reject{|x|x[:allowed].include?(x[:computed])}.map{|x|x[:key]}]
File.write(out,JSON.generate({bindings:,bodies:,candidates:}))
