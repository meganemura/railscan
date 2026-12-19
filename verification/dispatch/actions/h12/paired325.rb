require "json"
root=ARGV.fetch(0)
reports=JSON.parse(File.read("#{root}/racc323/all291.json"))
rows=[]
reports.each do |r|
  grammar=r["name"].downcase
  files=%w[steep scarp].map{|c|"#{root}/paired324/#{grammar}-#{c}.json"}
  next unless files.all?{|f|File.size?(f)}
  a,b=files.map{|f|JSON.parse(File.read(f))}
  raise unless a["sha"]==b["sha"] && a["rows"].keys.sort==b["rows"].keys.sort
  r["rows"].each do |site|
    raise unless site["sha"]==a["sha"]
    name=site["key"].last
    rows<<[grammar,name,site["status"],a["rows"].fetch(name),b["rows"].fetch(name)]
  end
end
p [rows.size,rows.count{|r|r[3]!=r[4]},rows.map{|r|r[3]}.tally,rows.map{|r|r[4]}.tally]
p rows.select{|r|r[2]=="already"}.map{|r|r[3,2]}.tally
File.write("#{root}/paired325.json",JSON.generate(rows))
