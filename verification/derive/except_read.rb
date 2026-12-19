require "rbs"
require "open3"
require_relative "bridge133"
root,path,out=ARGV
src=File.read("#{root}/app/models/hotspot_doc.rb")
["attributes.except(\"id\")","terms: t.terms","self.matched_terms = contributions.sort_by { |_, c| -c }.to_h"].each { raise unless src.include?(_1) }
table=File.read("#{root}/db/schema.rb").split('create_table "hotspot_docs",').fetch(1).split(/^  end/).first
types={"comment_id"=>["::Integer"],"token_count"=>["::Integer"],"bad"=>["bool"],"logit"=>["::Float"],
  "created_at"=>["::Time","::ActiveSupport::TimeWithZone"],"terms"=>["::Array[::String]"],"matched_terms"=>["::Hash[::String, ::Float]"]}
raise unless table.scan(/^    t\.(?!index)\w+ "(\w+)"/).flatten.sort==types.keys.sort
ms=RBS::Parser.parse_signature(File.read(path)).last.select { _1.name.to_s=="::HotspotDoc" }
  .flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name==:row }
raise unless ms.one? && ms.first.kind==:instance && ms.first.overloads.one?
sig=ms.first.overloads.first.method_type
t=sig.type.return_type
raise unless !sig.block && sig.type.param_to_s.empty? && t.name.to_s=="::Hash" && t.args.first.to_s=="::String"
decoded=t.args.last.types.map(&:to_s)
columns=types.map { |k,v| [k,v+["nil"]] }+[["id",["::Integer"]]]
d={columns:columns,decoded:decoded}
bad=decoded.map { d.merge(decoded:decoded-[_1]) }+[d.merge(columns:columns+[["extra",["::Symbol"]]])]
File.write(out,JSON.generate([d]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ExceptRow.lean",out)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [types.size,bad.size]
