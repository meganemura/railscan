require "digest"
require "json"
require "fileutils"
require "rbs"
require "open3"
app,base,out=ARGV
def pin(path,sha)
  src=File.read(path)
  raise path unless Digest::SHA256.hexdigest(src)==sha
  src
end
source=pin("#{app}/app/models/embed_provider.rb","8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec")
account=pin("#{app}/app/models/account.rb","b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc")
path="embed_provider.rbs"
src=pin("#{base}/sig/#{path}","150a98875bc4ac960af8458921c6eb34992e8d3921e8940f939c0e4e0c07fc01")
rows=JSON.parse(pin("#{base}/decoded.json","73e6035dd3171c994ab68e9e1825c3a375413b5597fd0451822165b2c6bd47fe"))
expected,actual=JSON.parse(pin("#{base}/certificate.json","68ccdfee983009c403ff68891083f8c5b5da16e7b682f637d8ffd47c154b38fc"))
raise unless expected==actual
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
name="::persisted_document"
plain="::oauth_json_value"
file="#{out}/sig/persisted_document.rbs"
raise if File.exist?(file)
File.write(file,"type persisted_document = nil | bool | ::String | ::Integer | ::Float | ::Date | ::DateTime | ::Time | ::ActiveSupport::TimeWithZone | ::Array[#{name}] | ::Hash[::String, #{name}]\n")
rules={}
[306,309,315,323].each do |id|
  r=rows.fetch(id-2)
  key=r["key"].first(3)
  e=expected.find{|v|JSON.parse(v["key"])==[path,*key]}
  raise unless e["branches"].one? && e["branches"].first.scan(plain).size==1
  old=e["branches"].first
  prefix="  private def self.#{key.last}: "
  lines=src.lines.select{|l|l.start_with?(prefix)}
  raise unless lines.one? && RBS::Parser.parse_method_type(lines.first.delete_prefix(prefix).strip).to_s==old
  fresh=old.sub(plain,name)
  src=src.sub(lines.first){prefix+fresh+"\n"}
  e["branches"]=[fresh]
  ty=r["type"].sub(plain,name)
  rules[id]=[ty,"redecode with temporal leaves"]
  r.merge!("type"=>ty,"decoded"=>ty)
end
File.write("#{out}/sig/#{path}",src)
decl=RBS::Parser.parse_signature(File.read("#{out}/sig/#{path}")).last.find{|d|d.name.to_s=="::EmbedProvider"}
ms=decl.members.grep(RBS::AST::Members::MethodDefinition)
inputs=[306,309,315,320,323].map do |id|
  r=rows.fetch(id-2)
  key=r["key"].first(3)
  hits=ms.select{|m|m.name.to_s==key.last && m.kind==:singleton}
  raise unless hits.one? && hits.first.overloads.one?
  mt=hits.first.overloads.first.method_type
  actual.find{|v|JSON.parse(v["key"])==[path,*key]}["branches"]=[mt.to_s]
  [id,(id==320 ? mt.type.return_type : mt.type.required_positionals.first.type).to_s]
end
raise unless expected==actual
def grammar(dir,name)
  ds=RBS::Parser.parse_signature(File.read("#{dir}/sig/#{name}.rbs")).last
  raise unless ds.one? && ds.first.name.to_s==name && ds.first.type_params.empty?
  ds.first.type.types.map(&:to_s)
end
cert={plain:grammar(out,"oauth_json_value"),dated:grammar(out,"persisted_document"),inputs:inputs}
bad=cert.flat_map{|k,v|v.map{|x|cert.merge(k=>v-[x])}}
bad<<cert.merge(dated:cert[:dated]+["untyped"])
bad<<cert.merge(inputs:inputs.map{|i,t|[i,i==320 ? t.sub(plain,name) : t]})
proof="#{out}/layout.json"
File.write(proof,JSON.generate([cert]+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"DatedDocument.lean"),proof)
raise log[0,650] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]+[false]*bad.size
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/certificate.json",JSON.generate([expected,actual]))
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,source:[source,account].map{|s|Digest::SHA256.hexdigest(s)},
  requires:["standard fresh decode, string keys, dates restricted to the four nominal classes",
  "no untracked dirty cache, custom coder, mutation, additional input paths or dispatch changes",
  "standard temporal Array conversion preserves document membership, not length",
  "normal conversion and normalization contracts for result fields independently required"]}))
p [rules.size,bad.size,inputs]
