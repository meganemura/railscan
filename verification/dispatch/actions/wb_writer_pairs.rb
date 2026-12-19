require "json"
require "digest"
require "rbs"
ledger,base=ARGV
record=JSON.parse(File.read(ledger))
raise unless record.fetch("peer")[4]=="B33d4e9b42388" && record.fetch("held").empty?
inputs={"page"=>%w[body],"section"=>%w[body theme],"picture"=>%w[image caption]}
proof={ledger:Digest::SHA256.file(ledger).hexdigest,pins:{},pairs:[],
       requires:["closed controller origins, filtered keys only, ordinary persisted writers",
         "unchanged delegated class and argument across duplication, no generated fallback outside recorded writers"],
       unknown:["external edits and literal test hashes","setter domain, coercion, validation, callbacks, rollback"]}
inputs.keys.product(inputs.keys).each do |origin,target|
  file=base+"/"+target+".rbs"
  proof[:pins][target]=Digest::SHA256.file(file).hexdigest
  methods=RBS::Parser.parse_signature(File.read(file)).last.flat_map(&:members)
  writers=methods.grep(RBS::AST::Members::MethodDefinition).select { |m| m.kind==:instance }.map { |m| m.name.to_s }
  yes,no=inputs.fetch(origin).partition { |k| writers.include?(k+"=") }
  proof[:pairs]<<{origin:origin,target:target,writers:yes,unresolved:no}
end
puts JSON.pretty_generate(proof)
