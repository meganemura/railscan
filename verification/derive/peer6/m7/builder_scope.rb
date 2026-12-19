require_relative "mint_replay"
require "open3"
require "fileutils"
root,ledger,out=ARGV
data=JSON.parse(pin(ledger,"8b3481bbf3cd8dfd22af3f52ee24fe32faf4942b4d69aa2536a436a295d22b54"))
sites=data.fetch("calls").select{|a|a[2]=="markdown_area"}
raise unless sites.size==1 && sites.first[3]==[':body','toolbar: "house_toolbar", required: true, autofocus: true, class: "page__editor"']
pin("#{root}/sig/action_text/tag_helper.rbs","585be968db8d06114f5d8d5dde8b90ad9a1196eea6c9df6dede991332ea8793b")
path="action_view/helpers/form_builder.rbs"
src=pin("#{root}/sig/#{path}","a5dcaa4539afebb09f62a72be00dea2a773ab69d0efeaa3f1efc15f51a8d83a5")
log,ok=Open3.capture2e("lean",File.join(__dir__,"ForwardKeys.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
from="def markdown_area: (untyped method, **untyped options) ?{ (?) -> untyped } -> untyped"
ty="(:body method, toolbar: ::String, required: bool, autofocus: bool, class: ::String) -> ::String"
raise unless src.scan(from).one?
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
File.write("#{out}/sig/#{path}",src.sub(from,"def markdown_area: #{ty}"))
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
owner="::ActionView::Helpers::FormBuilder"
name=env.class_decls.keys.find{|x|x.to_s==owner}
m=builder.build_instance(name).methods.fetch(:markdown_area)
raise unless m.public? && m.defined_in.to_s==owner && m.method_types.map(&:to_s)==[ty]
target=env.class_decls.keys.find{|x|x.to_s=="::ActionText::TagHelper"}
fn=builder.build_instance(target).methods.fetch(:markdown_area).method_types
raise unless fn.one? && fn.first.type.optional_keywords.fetch(:value).type.to_s=="nil" &&
  fn.first.type.rest_keywords.type.to_s=="::String | bool" && fn.first.type.return_type.to_s=="::String"
puts m.method_types
