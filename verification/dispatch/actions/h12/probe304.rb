require "json"
require "digest"
require "rbs"
require "parser/ruby34"
class Other304 < Parser::Builders::Default
  def preexe(*) = "other"
end
data=JSON.parse(File.read(ARGV.fetch(0)))
baseline=JSON.parse(File.read(ARGV.fetch(1)))
base=Parser::Base.instance_method(:initialize).source_location.first
data["base"]=Digest::SHA256.file(base).hexdigest
raise unless data["builder"]==Digest::SHA256.file(Parser::Builders::Default.instance_method(:n).source_location.first).hexdigest
rows=data.fetch("results").flat_map do |r|
  name=r.fetch("name")
  require "parser/#{name.downcase}"
  host=Parser.const_get(name)
  raise unless host.new.instance_variable_get(:@builder).instance_of?(Parser::Builders::Default)
  original=baseline.find{|v|v["name"]==name}.fetch("rows").to_h{|v|[v["key"],v]}
  r.fetch("found").map do |candidate|
    line,method=candidate.fetch("key")
    source=original.fetch([line,method])
    raise unless source["status"]=="unsupported" && source["sha"]==r["sha"]
    path,at=host.instance_method(method).source_location
    raise unless at==line
    candidate.merge("host"=>name,"path"=>path)
  end
end
rows.map{|r|r["path"]}.uniq.each do |p|
  raise unless Digest::SHA256.file(p).hexdigest==data["results"].find{|r|r["name"].downcase==File.basename(p,".rb")}["sha"]
end
raise unless rows.any?{|r|r["host"]=="Ruby34" && r["key"].last=="_reduce_9"}
raise unless Parser::Ruby34.new(Other304.new).send(:_reduce_9,[nil,[]],[],nil)=="other"
active=->(*holds){rows.select{|r|r["active"] && !r["deps"].intersect?(holds)}}
raise unless active.call("exact_default_builder").empty? && active.call("n").empty?
sig="(untyped, untyped, untyped) -> ::Parser::AST::Node"
RBS::Parser.parse_method_type(sig)
data["conditional"]=active.call.map{|r|[r["host"],r["key"].last,sig]}
File.write(ARGV.fetch(2),JSON.generate(data))
p [active.call.size,active.call("binary_op").size,active.call("preexe").size]
