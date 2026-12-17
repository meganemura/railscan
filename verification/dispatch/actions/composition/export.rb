# Freeze only generated results and definition identities; never copy RBS files.
require "json"
require "digest"
read=->(name){ JSON.parse(File.read(name)) }
prefix,prior,overlay,source=ARGV
facts=read.call("#{source}/full/facts.json")
index=read.call(prefix+".json")
rows=read.call(overlay+"-slots.json")
callback=read.call(prefix+"-relations.json")["added"].select { _1["off"].include?("callbacks") }.map { _1.values_at("owner","name") }
keys=read.call(prefix+"-keys.json")
ledger=read.call(prefix+"-permission.json")["ledger"]
result=rows.filter_map do |r|
  next if r["before"]==r["after"]
  key=r.values_at("owner","name")
  record=index.find { _1.values_at("owner","name")==key }
  raise unless record && record["match"]
  file=record["file"]
  name=r["name"]
  target=[overlay,prior].map { "#{_1}/#{file}" }.find { File.exist?(_1) }
  line=File.readlines(target).grep(/^  (?:private )?def #{Regexp.escape(name)}: /)
  raise unless line.size==1
  type=r["after"].first
  deps=[]
  # Additional dependencies from the after, page, logic and tail ledgers.
  deps<<"callback" if callback.include?(key)
  deps<<"cache" if r["after"].last.start_with?("{ () ->")
  permission=nil
  if type.include?("_AllowedParameters")
    check=keys.find { _1.values_at("file","name")==[file,name] }
    raise unless check["destinations"].all? { _1["missing"].empty? }
    models=check["destinations"].map { _1["model"] }.uniq
    permission=ledger.select { models.include?(_1[0]) }.map { _1.take(3) }
    deps<<"permission"
  end
  [r["path"],r["byte"],*key,file,line.first.strip,deps,permission]
end
raise unless result.size==53
%w[after logic tail].each do |stage|
  data=read.call("#{overlay.sub(/tail$/,"")}#{stage}.json")
  (data["changes"]||data["evidence"]).each do |row|
    hit=result.find { _1[2,2]==row.values_at("owner","name") }
    next unless hit
    payload=(row["trace"]||row["deps"]).to_json
    hit[6]<<"callback" if payload.include?("app/controllers/concerns/") || payload.include?("registration")
  end
end
pages=read.call(overlay.sub(/tail$/,"full")+".json")["ledger"]
pages.each do |p|
  next unless p["origins"].any? { _1["host"] }
  result.select { _1[2]==p["owner"] && [p["name"],p["wrapper"]].include?(_1[3]) }.each { _1[6]<<"callback" }
end
def hash(v)
  Digest::SHA256.hexdigest(JSON.generate(v))
end
src=facts["inputs"]["files"].select { |k,v| k.start_with?("app/controllers/","app/models/","app/helpers/") }.sort
callbacks=facts["controllers"].sort_by { _1["name"] }.map { _1.values_at("name","callbacks") }
puts JSON.generate({revision:"75c67854",rails:facts["rails"],sources:hash(src),callbacks:hash(callbacks),results:result})
