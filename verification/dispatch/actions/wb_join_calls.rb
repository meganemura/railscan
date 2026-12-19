require "json"
require "digest"
def calls(path)
  f=JSON.parse(File.read(path))
  rows=Hash.new{|h,k|h[k]=[]}
  f.fetch("files").each do |file|
    next unless file["kind"]=="ruby"
    file.fetch("calls").each do |r|
      rows[[file.fetch("path"),*r.values_at("start","end","method_name")]]<<r.values_at("kind","method_decls","return_type")
    end
  end
  [rows,f["failed"]]
end
out,*reports=ARGV
raise unless reports.size==8
observed=reports.each_slice(4).map do |paths|
  base,clock,callback,both=paths.map{|p|calls(p)}
  raise unless [clock,callback,both].all?{|r|r.last==base.last && r.first.keys.sort_by(&:to_s)==base.first.keys.sort_by(&:to_s)}
  changes=base.first.filter_map do |key,b|
    c,a,z=[clock,callback,both].map{|r|r.first.fetch(key)}
    next if [c,a,z].all?{|v|v==b}
    raise key.inspect unless [b,c,a,z].all?(&:one?) && (c==b) != (a==b)
    raise unless z==(c==b ? a : c)
    kind,decls,type=z.first
    raise unless kind=="typed" && b.first==[kind,decls,"untyped"] && type && !type.include?("untyped")
    [key,c==b ? "registration" : "clock",decls,type]
  end
  raise unless changes.map{|r|r[1]}.tally=={"clock"=>24,"registration"=>50}
  changes.sort_by(&:to_s)
end
raise unless observed.first==observed.last
File.write(out,JSON.generate({changes:observed.first,inputs:reports.map{|p|Digest::SHA256.file(p).hexdigest},verified:false,rename:false}))
puts observed.first.size
