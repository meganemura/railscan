require "json"
base,full,none,lock,callback,attachment,before,after,*reports=ARGV
def read(path)
  File.readlines(path,chomp:true).to_h do |line|
    *key,type=line.split("\t")
    [key,type]
  end
end
old=read(before)
fresh=read(after)
raise unless old.size==943 && old.keys.sort==fresh.keys.sort
changed=old.select { |k,v| fresh[k]!=v }
raise unless changed.size==8 && changed.values.uniq==["untyped"]
[full,none,lock,callback,attachment].zip([0,7,2,1,1]).each do |dir,count|
  changes=JSON.parse(File.read(dir+".json")).fetch("changes")
  raise unless changes.count { _1["held"] }==count
  changes.each do |c|
    owner,_,name=c["key"]
    stem=owner.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase
    sig=File.read(dir+"/"+stem+".rbs")
    raise unless sig.include?(name+": "+c[c["held"] ? "current" : "after"])
  end
end
reports.each do |path|
  j=JSON.parse(File.read(path))
  normalize=->(key){j.fetch(key).map { |e| e.to_json.gsub(/T\(\d+\)/,"T(n)") }}
  removed=normalize["errors_removed"]
  added=normalize["errors_added"]
  raise unless (added-removed).empty?
  p [path,changed.size,j["drift"].size,j["gains"].size,(removed-added).size]
end
