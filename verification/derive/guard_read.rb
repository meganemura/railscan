require "rbs"
require "json"
require "open3"
path,out=ARGV
decls=RBS::Parser.parse_signature(File.read(path)).last
blocks={nil=>"none","?{ (::String) -> void }"=>"optionalString","{ () -> void }"=>"requiredEmpty"}
ds=[["::StoryText",:cached?,"cached"],["::StoriesController",:track_story_reads,"around"],
    ["::StoriesController",:create,"create"]].map do |owner,name,site|
  members=decls.select { _1.name.to_s==owner }.flat_map(&:members)
    .grep(RBS::AST::Members::MethodDefinition).select { _1.name==name }
  raise unless members.one? && members.first.overloads.one?
  m=members.first
  raise unless m.kind==(site=="cached" ? :singleton : :instance)
  raise unless (m.visibility==:private)==(site=="around")
  sig=m.overloads.first.method_type
  raise unless sig.type.param_to_s==(site=="cached" ? "::Story" : "")
  ret=sig.type.return_type
  results=ret.to_s=="bool" ? %w[true false] : ret.types.map(&:to_s)
  {site:site,block:blocks.fetch(sig.block&.location&.source),results:results}
end
bad=ds.flat_map do |d|
  d[:results].map { d.merge(results:d[:results]-[_1]) } +
    (blocks.values-[d[:block]]).map { d.merge(block:_1) }
end
File.write(out,JSON.generate(ds+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/GuardYield.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*ds.size+[false]*bad.size
p [ds.size,bad.size]
