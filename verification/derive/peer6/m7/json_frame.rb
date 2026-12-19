require_relative "forward_catalog"
app,base,out=ARGV
s=pin("#{app}/app/models/oauth/error.rb","3f5015c9fba16c0ec54f6fd8f0f7858126a6fdf85d4f5c1c1ae84cd0e6b86072")
body=Prism.parse(s).value.statements.body.first.body.body
n=body.select{|x|Prism::DefNode===x && x.name==:as_json}
raise unless n.one? && n.first.parameters.slice=="*" &&
  n.first.body.slice=="{ error: @code.to_s, error_description: @description }.compact"
path="sig/oauth/error.rbs"
src=pin("#{base}/#{path}","b061f6f5effc6e8fa1e7d34e3bd2ac3f8f824ea0ce52d25b7ac7f548f1717305")
raise unless src.scan("def as_json: (*untyped)").one?
Dir.mkdir(out)
%w[RestFrame JsonFrame].each{|name|FileUtils.cp("#{__dir__}/#{name}.lean",out)}
Dir.chdir(out) do
  abort unless system("lean","-o","RestFrame.olean","RestFrame.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","JsonFrame.lean")
end
FileUtils.cp_r("#{base}/sig",out)
File.write("#{out}/#{path}",src.sub("def as_json: (*untyped)","def as_json: [A] (*A)"))
b,names=builder(out)
ms=b.build_instance(names.fetch("::Oauth::Error")).methods
m=ms.fetch(:as_json)
raise unless bound(m,"::Oauth::Error") && m.method_types.one?
mt=m.method_types.first
param=mt.type.rest_positionals.type
raise unless mt.type_params.map(&:name)==[:A] && RBS::Types::Variable===param && param.name==:A
raise unless mt.type.return_type.to_s=="{ error: ::String, ?error_description: ::String }"
raise unless ms.fetch(:code).method_types.map{|t|t.type.return_type.to_s}==["::Symbol"] &&
  ms.fetch(:description).method_types.map{|t|t.type.return_type.to_s}==["::String?"]
puts mt
expected,read=JSON.parse(File.read("#{base}/certificate.json"))
raise unless expected==read
key=["oauth/error.rbs","::Oauth::Error","false","as_json"]
def find_json(rows,key)
  hits=rows.select{|e|JSON.parse(e.fetch("key"))==key}
  raise unless hits.one? && hits.first.fetch("branches").one?
  hits.first
end
e=find_json(expected,key)
raise unless e["branches"][0].start_with?("(*untyped) ")
e["branches"][0].sub!("(*untyped)","[A] (*A)")
decls=RBS::Parser.parse_signature(File.read("#{out}/#{path}")).last
decl=decls.find{|x|x.name.to_s=="::Oauth::Error"}
own=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|x|x.kind==:instance && x.name==:as_json}
raise unless own.one?
find_json(read,key)["branches"]=branches(own.first)
raise unless expected==read
File.write("#{out}/certificate.json",JSON.generate([expected,read]))
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
