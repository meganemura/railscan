require "rbs"
require "json"
require "digest"
dir=ARGV.fetch(0)
sites=JSON.load_file("#{dir}/xhr.json").fetch("sites")
raise unless sites.map{|s|s.values_at("owner","method")}.uniq.size==9
expected=sites.map do |s|
  file=File.read("verification/targets/lobsters/"+s.fetch("file"))
  raise unless Digest::SHA256.hexdigest(file)==s.fetch("sha") &&
    file.byteslice(s.fetch("offset"),12)=="request.xhr?"
  s.values_at("file","offset","method").join("\t")
end
4.times do |i|
  rows=File.readlines("#{dir}/xhr#{i}.tsv",chomp:true).map do |line|
    path,offset,name,sig=line.split("\t")
    t=RBS::Parser.parse_method_type(sig)
    raise unless t.type.return_type.is_a?(RBS::Types::Bases::Bool) && t.to_s=="() -> bool"
    [path,offset,name].join("\t")
  end
  raise unless rows==(i<2 ? expected : [])
end
