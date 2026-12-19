require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"lib/markdown_renderer.rb"=>"d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe",
"lib/rails_ext/action_text_markdown.rb"=>"e788e56970549cd7c45349e1c87cdccb95ca7459f07dc99ba13157ed13060293",
"app/models/page.rb"=>"4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde",
"app/controllers/books_controller.rb"=>"cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
"app/controllers/pictures_controller.rb"=>"2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35",
"app/controllers/concerns/uploaded_files.rb"=>"6cc3e8e5fb45ef90b4093a7c40d156e84353a6d529d6fba55918d1c0c38ff838",
"app/controllers/action_text/markdown/uploads_controller.rb"=>"cb85f54e055402fdaccecab530dc03c5711c984d9a458203fb25ba71a9063c7c",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","a891fcc52996153debafcee6a5dcd8ff32628977f082fa6bd77b1cafc14601d0"))
e,d=JSON.parse(pin("#{prior}/certificate.json","9e644e8da5c104a27f862edb37a4458377c2a8e69dae6637c17c736b42063a8d"))
raise unless e==d
scalar=%w[nil bool ::String ::Integer ::Float ::ActionDispatch::Http::UploadedFile]
direct=scalar+%w[::ActionController::Parameters ::Array[::upload_param]]
routes={444=>[["::Hash[::Symbol, bool]"]],904=>[direct,scalar,scalar]}
rules={444=>[routes[444].first.first,1001],904=>[direct.join(" | "),1002,1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({
  rules:rules,pins:pins,routes:routes,
  premises:{1001=>"sole explicit constructor call in build, stable filter_html: false config shared with Redcarpet; rest element bound, no arbitrary arity guarantee",
    1002=>"standard Rails JSON/form/multipart tree with files, no injected values, hash converted to Parameters recursively on lookup",
    1003=>"only direct file param and scalar-permitted image/cover values in reject, no array keys with bracket suffix matching these names"},
  withdrawal:"additional calls, config writes, custom parsers, params injection or alias drift revoke affected slots"
}))
apply_overlay(prior,out,a,e,d,rules)
path="#{out}/sig/upload_param.rbs"
File.write(path,"type upload_param = #{direct.join(' | ')}\n",mode:"wx")
require_relative "check_branch_cover"
decls=RBS::Parser.parse_signature(File.read(path)).last
raise unless decls.one? && decls.first.name.to_s=="upload_param" && atoms(decls.first.type)==direct
check_branch_cover(a,routes,out)
