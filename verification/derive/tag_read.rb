require "rbs"
require "open3"
require_relative "bridge133"
root,rbs,out=ARGV
decls=RBS::Parser.parse_signature(File.read(rbs)).last
ms=decls.select { _1.name.to_s=="::ApplicationHelper" }.flat_map(&:members)
  .grep(RBS::AST::Members::MethodDefinition).select { _1.name==:tag }
raise unless ms.one? && ms.first.overloads.one? && ms.first.kind==:instance
sig=ms.first.overloads.first.method_type
f=sig.type
raise if sig.block || f.has_keyword? || f.rest_positionals || !f.required_positionals.empty? || !f.trailing_positionals.empty?
domains={"::String | ::Symbol | nil"=>%w[nil text symbol],
  "{ href: ::String, rev: ::Symbol, rel: ::String } | nil"=>%w[nil link],"bool"=>%w[true false]}
types={"::ActionView::Helpers::TagHelper::TagBuilder"=>"builder","::ActiveSupport::SafeBuffer"=>"buffer"}
params=f.optional_positionals.map { domains.fetch(_1.type.to_s) }
returns=f.return_type.types.map { types.fetch(_1.to_s) }
rows=Bridge133.inventory(root).select { _1[:key]==["::ApplicationHelper","instance","tag"] }
raise unless rows.one?
n=rows.first[:node]
raise unless n.body.slice.strip=="super"
defaults=n.parameters.optionals.map { _1.value.slice }
d={optional:params,results:returns,defaults:defaults}
bad=returns.map { d.merge(results:returns-[_1]) } +
  [d.merge(defaults:%w[nil nil false true]),d.merge(optional:params.reverse),d.merge(optional:params.take(3))]
File.write(out,JSON.generate([d]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/TagForward.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [d,bad.size]
