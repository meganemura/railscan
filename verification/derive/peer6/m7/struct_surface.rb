require_relative "mint_replay"
require "open3"
require "fileutils"
base,out=ARGV
spec=JSON.parse(pin("#{base}/state.json","311f4bea00c07285d9d03a9e09f783a875f6a9f580266ca71a5243b8c2ec1501")).take(2)
owners=%w[::EmbedProvider::Resolution ::ClientMetadataDocumentTestHelper::FakeHttp::Response]
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[certificate.json decoded.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
%w[embed_provider/resolution client_metadata_document_test_helper/fake_http/response].zip(spec).each do |stem,c|
  file="#{out}/sig/#{stem}.rbs"
  raw=File.read(file)
  c.fetch("constructor").each do |field,ty|
    reader="  def #{field}: () ?{ (?) -> untyped } -> #{ty}\n"
    writer="  def #{field}=: (untyped) ?{ (?) -> untyped } -> untyped\n"
    raise unless raw.sub!(reader){reader.chomp+"?\n"}
    raise unless raw.sub!(writer){writer.gsub(/\(untyped\)/){"(#{ty})"}.sub(/-> untyped$/){"-> #{ty}"}}
    raise unless raw.gsub!("?#{field}: untyped"){"?#{field}: #{ty}"}
    raise unless raw.sub!("?untyped #{field}"){"?#{ty} #{field}"}
  end
  File.write(file,raw)
end
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
bad=[]
good=owners.zip(spec).map do |owner,c|
  key=env.class_decls.keys.find{|k|k.to_s==owner}
  fields=c.fetch("fields")
  members=builder.build_instance(key).methods
  one=lambda do |field|
    m=members.fetch(field.to_sym)
    raise unless m.defined_in==key && m.accessibility==:public && m.method_types.one?
    m.method_types.first.type
  end
  readers=fields.map{|k|[k,one.call(k).return_type.to_s]}
  setters=fields.map do |k|
    f=one.call(k+"=")
    raise unless f.required_positionals.one?
    [k,[f.required_positionals.first.type.to_s,f.return_type.to_s]]
  end
  sm=builder.build_singleton(key).methods
  branches=[:new,:[]].flat_map do |k|
    m=sm.fetch(k)
    raise unless m.method_types.size==2 && m.accessibility==:public
    m.method_types.map do |mt|
      f=mt.type
      raise unless f.required_positionals.empty? && f.required_keywords.empty? &&
        !f.rest_keywords && !f.rest_positionals && f.trailing_positionals.empty?
      raise f.return_type.to_s unless f.return_type.to_s=="instance" && m.defined_in==key
      if f.optional_keywords.empty?
        ["#{k}-pos",f.optional_positionals.map{|p|[p.name.to_s,p.type.to_s]}]
      else
        raise unless f.optional_positionals.empty?
        ["#{k}-key",f.optional_keywords.map{|n,p|[n.to_s,p.type.to_s]}]
      end
    end
  end
  row={fields:fields,types:c.fetch("source"),readers:readers,setters:setters,branches:branches}
  bad << row.merge(readers:c.fetch("readers")) << row.merge(setters:[])
  bad << row.merge(setters:setters.map{|k,(arg,_)|[k,[arg,"untyped"]]})
  branches.each{|b|bad << row.merge(branches:branches-[b])}
  row
end
file="#{out}/surface.json"
File.write(file,JSON.generate(good+bad))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"StructSurface.lean"),file)
puts log
raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*2+[false]*14
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},credit:false,requires:[
  "hypothetical domain only, no mixed positional and keyword forms, typed bound inputs",
  "all writes including inherited []= and alias effects preserve field bounds",
  "stable nested values; consumers need separate nil checks"]}))
