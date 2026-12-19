require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
files=Dir.chdir(root) do
  Dir.glob("test/**/*.rb").sort.filter_map do |f|
    bytes=File.binread(f)
    "#{Digest::SHA256.hexdigest(bytes)}  #{f}\n" if bytes.match?(/serve_metadata_document|resolve_hosts_to|@fake_http/)
  end
end
raise unless Digest::SHA256.hexdigest(files.join)=="ceb0d4d1d6aa435df37bbba19d7aab062988e803b18e0e594e03c7cad1e450ce"
stem="client_metadata_document_test_helper"
names=[stem,stem+"/fake_http",stem+"/fake_http/response"]
pair="[::String, ::String]"
str="::String"
arr="::Array[::String]"
rules=[
 [0,"resolve_hosts_to","addresses",str,%w[address]],
 [0,"serve_metadata_document","body",str+"?",%w[store]],
 [0,"serve_metadata_document","code",str,%w[store]],
 [0,"serve_metadata_document","url",str,%w[store]],
 [0,"serve_metadata_document",nil,pair,%w[store]],
 [1,"documents",nil,"::Hash[::String, #{pair}]",%w[store]],
 [1,"unreachable_addresses",nil,arr,%w[address]],
 [2,"read_body",nil,arr,%w[store scan]],
 [1,"request_get","headers","::Hash[::String, ::String]",%w[caller]],
 [1,"request_get","path",str,%w[caller]],
 [1,"start","host",str,%w[caller]],
 [1,"start","port","::Integer",%w[caller]],
 [1,"start","proxy","nil",%w[caller]],
 [1,"start",:yield,"::ClientMetadataDocumentTestHelper::FakeHttp",%w[yield]],
 [1,"request_get",:yield,"::ClientMetadataDocumentTestHelper::FakeHttp::Response",%w[yield store]]]
FileUtils.cp_r(base,out)
rules.each do |idx,name,arg,type,deps|
  next if hold.intersect?(deps+["all"])
  path=out+"/"+names[idx]+".rbs"
  src=File.read(path)
  rows=src.lines.select { _1.include?("def #{name}: ") }
  raise unless rows.one?
  row=rows.first.dup
  case arg
  when nil then raise unless row.sub!(/ -> untyped$/," -> "+type)
  when :yield
    row.sub!(": (",": [Result] (")
    raise unless row.sub!("?{ (?) -> untyped } -> untyped","?{ (#{type}) -> Result } -> Result")
  else
    raise unless row.sub!("untyped "+arg,type+" "+arg) || row.sub!(arg+": untyped",arg+": "+type)
  end
  updated=src.sub(rows.first){row}
  RBS::Parser.parse_signature(updated)
  File.write(path,updated)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,files:files,rules:rules,held:hold,
  source:"398288b1 premises 1003-1007, remapped by method and slot",
  assumes:{address:"closed string writes",store:"closed string fixture pairs, ordinary JSON and no external mutation",
    scan:"normal noncapturing scan and no block break",caller:"standard URI accessors and reviewed test substitution only",
    yield:"single final positional yield, absent block raises, no overriding or nonlocal exit"},
  invalidate:"recheck affected fixture, writer set and caller on boot, source or dispatch change",verified:false,rename:false}))
