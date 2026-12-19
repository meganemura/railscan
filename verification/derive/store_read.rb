require "rbs"
require "json"
require "open3"
path,out=ARGV
ms=RBS::Parser.parse_signature(File.read(path)).last.select { _1.name.to_s=="::Keystore" }
  .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
get,put,read=%i[value_for put readthrough_cache].map do |n|
  found=ms.select { _1.kind==:singleton && _1.name==n }
  raise unless found.one? && found.first.overloads.one?
  sig=found.first.overloads.first.method_type
  f=sig.type
  raise if f.has_keyword? || f.rest_positionals || !f.optional_positionals.empty? || !f.trailing_positionals.empty?
  raise unless f.required_positionals.size==(n==:put ? 2 : 1) && f.required_positionals.first.type.to_s=="::String"
  sig
end
raise unless !get.block && !put.block && read.block.required && read.block.type.param_to_s=="::Proc"
raise unless get.type.return_type.to_s=="::Integer?" && put.type.return_type.to_s=="true"
union=->(t){t.types.map(&:to_s)}
c={lookupTypes:[get.type.return_type.type.to_s,"nil"],
  writable:union.call(put.type.required_positionals.last.type),
  blockTypes:union.call(read.block.type.return_type),result:union.call(read.type.return_type)}
bad=%i[writable result].flat_map { |k| c[k].map { |t| c.merge(k=>c[k]-[t]) } }
bad << c.merge(blockTypes:c[:blockTypes]+["::String"]) << c.merge(lookupTypes:c[:lookupTypes]+["::String"])
File.write(out,JSON.generate([c]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ReadThrough.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [c,bad.size]
