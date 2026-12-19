require "json"
require "digest"
base,run,delta=ARGV
diff=JSON.parse(File.read(delta))
bindings=JSON.parse(File.read("#{run}/bindings.json")).fetch("bindings")
raise if bindings.empty?
%w[errors_added errors_removed held drift].each { raise unless diff.fetch(_1).empty? }
expected={"missing"=>[],"added"=>[]}
data=JSON.parse(File.read("#{run}/after.json"))["files"]
bindings.group_by { _1["site"]["site"].first }.each do |path,rows|
  source=File.binread("#{base}/#{path}")
  sha=Digest::SHA256.hexdigest(source)
  lines=source.lines
  file=data.find { _1["path"]==path }
  rows.each do |r|
    _,digest,a,b,name=r["site"]["site"]
    raise unless sha==digest && a["line"]==b["line"] && name.bytesize==r["synthetic"].bytesize
    expected["missing"] << [path,a,b,name]
    expected["added"] << [path,a,b,r["synthetic"]]
    line=lines.fetch(b["line"]-1)
    i=b["column"]-name.bytesize
    raise unless line[i,name.bytesize]==name
    line[i,name.bytesize]=r["synthetic"]
    calls=file["calls"].select { _1["start"]==a && _1["end"]==b && _1["method_name"]==r["synthetic"] }
    raise unless calls.one? && calls.first["return_type"]==r["effective"] && calls.first["kind"]=="typed"
  end
  raise unless lines.join==File.binread("#{run}/#{path}")
end
expected.each { |k,sites| raise unless sites.tally==diff.fetch(k).tally }
p [bindings.size,diff.fetch("gains").size]
