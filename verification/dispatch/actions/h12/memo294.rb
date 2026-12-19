require "json"
require "digest"
require "csv"
require "rbs"
rows=JSON.parse(File.read(ARGV.fetch(0)))
proofs=rows.filter_map do |r|
  raise unless Digest::SHA256.file(r.fetch("path")).hexdigest==r.fetch("sha")
  v=r.fetch("result")
  v if Hash===v
end
active=->(held){proofs.reject{|v|v.fetch("deps").intersect?(held)}}
parser=proofs.find{|v|v["owner"]=="CSV" && v["name"]=="parser"}
raise unless parser && parser["visibility"]=="private"
raise unless active.call(["slot:CSV:@parser"])==proofs-[parser]
raise unless active.call(["core_class_new"]).empty?
raise unless active.call(["new:RBS::Types::Bases::Any"]).size==proofs.size-2
csv=CSV.new("a,b")
a=csv.send(:parser)
raise unless CSV::Parser===a && csv.send(:parser).equal?(a)
csv.instance_variable_set(:@parser,false)
raise unless CSV::Parser===csv.send(:parser)
csv.instance_variable_set(:@parser,"foreign")
raise unless csv.send(:parser)=="foreign"
# Keep fragments keyed by owner outside the product signature graph.
fragments=active.call(ENV.fetch("HOLD","").split(",")).map do |v|
  type="() -> ::#{v["target"]}"
  RBS::Parser.parse_method_type(type)
  v.merge("method_type"=>type)
end
File.write(ARGV.fetch(1),JSON.pretty_generate(fragments))
p active:fragments.size,subjects:rows.size
