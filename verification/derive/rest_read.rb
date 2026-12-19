require "rbs"
require "json"
require "open3"
root,rbs,out=ARGV
calls=Dir.glob("#{root}/app/**/*.rb").sort.flat_map do |f|
  File.read(f).scan(/include FullTextSearch\[([^\]]+)\]/).map { _1.first.split(/,\s*/) }
end
raise unless calls.size==2 && calls.flatten.all? { /\A:\w+\z/.match?(_1) }
ms=RBS::Parser.parse_signature(File.read(rbs)).last.select { _1.name.to_s=="::FullTextSearch" }
  .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name==:[] }
raise unless ms.one? && ms.first.kind==:singleton && ms.first.overloads.one?
sig=ms.first.overloads.first.method_type
f=sig.type
raise if sig.block || f.has_keyword? || !f.required_positionals.empty? || !f.optional_positionals.empty? || !f.trailing_positionals.empty?
raise unless f.return_type.to_s=="::Module"
declared=f.rest_positionals.type.types.map(&:to_s)
d={calls:calls,declared:declared}
bad=declared.map { d.merge(declared:declared-[_1]) } +
  [d.merge(declared:declared+[":other"]),d.merge(calls:calls.take(1))]
File.write(out,JSON.generate([d]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/RestSites.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [d,bad.size]
