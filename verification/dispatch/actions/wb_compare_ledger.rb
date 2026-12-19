require "json"
require "digest"
file,coverage,out=ARGV
raise unless Digest::SHA256.file(file).hexdigest=="e1dc2e1bb8e8b92aba53c1c4633b906b44a3a098abf4761cfa9601826a46349f"
other=File.readlines(file,chomp:true).to_h do |line|
  mask,site,name=line.split
  [[site,name],mask]
end
rows=JSON.parse(File.read(coverage))
raise unless rows.size==286 && other.size==286
merged=rows.map do |row|
  owner,kind,name=row["key"]
  id=[row["file"].delete_prefix("app/models/")+":"+row["line"].to_s,owner+(kind=="instance" ? "#" : ".")+name]
  mask=other.delete(id) or raise id.inspect
  flags=row.values_at("before","after").map { {"partial_return"=>"P","unknown_return"=>"U"}.fetch(_1) }
  raise id.inspect unless flags.first==mask[0]
  {id:id,mask:mask+flags.last}
end
raise unless other.empty?
File.write(out,JSON.pretty_generate(merged))
p merged.map { _1[:mask] }.tally
p merged.select { _1[:mask].end_with?("PU") }
