require_relative "mint_replay"
require "open3"
prior,base,out=ARGV
keys,calls=JSON.parse(pin("#{prior}/keys.json","bb8750cb2e5ad63082ea5a8208be8155a915f85e27e4189208cc2f154011a0cc"))
ledger=JSON.parse(pin("#{base}/ledger.json","52f5c982fbb932ffb397d69d5296f528dcce9f09bc1640783bfacebfbc88ea45"))
owner="::TranslationsHelper"
name="TRANSLATIONS"
facts=ledger.fetch("constants").select{|r,_|JSON.parse(r.fetch("key"))==[owner,name]}
raise unless facts.one?
rows=facts.first.first.fetch("shape").fetch("table").fetch("rows")
raise unless rows.map(&:first).sort==keys
ds=RBS::Parser.parse_signature(File.read("#{base}/sig/translations_helper.rbs")).last.select{|d|d.name.to_s==owner}
raise unless ds.one?
ms=ds.first.members
table=ms.grep(RBS::AST::Declarations::Constant).select{|m|m.name.to_s==name}
raise unless table.one?
types=%i[translation_button translations_for].map do |k|
  hits=ms.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance && m.name==k}
  raise unless hits.one? && hits.first.overloads.one?
  args=hits.first.overloads.first.method_type.type.required_positionals
  raise unless args.one? && args.first.name==:translation_key
  args.first.type.to_s
end
cert={rows:rows,calls:calls,declared:types.first,forwarded:types.last,table:table.first.type.to_s}
bad=calls.map{|k|cert.merge(rows:rows.reject{|key,_|key==k})}
bad.concat([cert.merge(declared:"untyped"),cert.merge(forwarded:"untyped"),cert.merge(table:"untyped")])
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate([cert]+bad))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"TableRoute.lean"),file)
puts log
raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [calls.size,rows.sum{|_,r|r.size}]
