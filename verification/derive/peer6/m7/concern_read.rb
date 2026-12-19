require "rbs"
require "digest"
require "json"
dir=ARGV.fetch(0)
base=File.read("#{dir}/delegated.rbs")
raise unless Digest::SHA256.hexdigest(base)=="ee26e5de645a726086623b9b5efb4a12c5147bdd866fe8e7e2261484f85dcca4"
def decode(raw)
  RBS::Parser.parse_signature(raw).last.flat_map do |c|
    c.members.map{|m|[c.name.to_s,m.name.to_s,m.kind,m.overloads.map{|o|o.method_type.to_s}]}
  end
end
before=decode(base)
hosts=JSON.load_file("#{dir}/hosts.json")
%w[open initialized persisted].each do |phase|
  file="#{dir}/#{phase}_projection.rbs"
  File.write(file,base+File.read("#{dir}/#{phase}_hosts.rbs"))
  actual=decode(File.read(file))
  expected=hosts.map do |h|
    strong=case phase
    when "initialized" then h["field"]=="token"
    when "persisted" then h["owner"]!="User" || h["field"]!="username"
    else false
    end
    ["::"+h.fetch("owner"),h.fetch("field"),:instance,["() -> ::String"+(strong ? "" : "?")]]
  end
  raise unless actual==before+expected && actual.map{|r|r.take(3)}.uniq.size==actual.size
  p [phase,actual.size,expected.map(&:last).tally]
end
