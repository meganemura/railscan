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
revision="439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7"
raise unless File.read(root+"/Gemfile.lock").include?("revision: "+revision)
pins={
  "actionpack_lib_action_dispatch_routing_route_set.rb"=>"462a5e646691f707c209c2a14ac789cf8ce5fc94b6ef86144f149e0b24beb747",
  "actiontext_lib_action_text.rb"=>"19313aa760cd4b485c51529ac81d15d92e941d956b0e4e6d59583d1cdd2a124d",
  "actiontext_lib_action_text_deprecator.rb"=>"1345020d2dea9f694d1102d1a637a91cd705acb740f3a7433c7a9fe4c7987b93",
  "actiontext_lib_action_text_engine.rb"=>"14bd54451ae14b56f90474523fdaa62b8ea735b103fa692aec08a9d577786009",
  "railties_lib_rails_engine.rb"=>"715d6fbe48cb80281dffe001bc77b1cd82724e19a0bd88b265183487d5bad1b1",
  "railties_lib_rails_engine_lazy_route_set.rb"=>"2dcc46d14e086cf3e5b075584c5d210a890e34e9a3d18082e873c7b0e44c6266",
  "railties_lib_rails_paths.rb"=>"6837910d4932e1aaf487fdd5654d384f94e513a477db50ea41f07310d02db19f",
  "railties_lib_rails_railtie.rb"=>"71661c462071e2d364087a5dd01b82a78968fb7ef83d767c0ab51427e1f93d71",
}
keys=%w[routes html deprecated isolate engine lazy paths missing]
raise unless pins.size==keys.size
keys.zip(pins).each do |key,(file,digest)|
  path=File.join(ENV.fetch("SOURCES"),file)
  hold<<key unless File.file?(path) && Digest::SHA256.file(path).hexdigest==digest
end
ns=JSON.parse(File.read(full+"/facts.json"))["namespaces"].find{|v|v["name"]=="ActionText"}
common=%w[engine isolate]
rules={
 "deprecator"=>["::ActiveSupport::Deprecation",%w[deprecated cache]],
 "html_document_class"=>["::Class",%w[html cache]],
 "html_document_fragment_class"=>["::Class",%w[html cache]],
 "railtie_namespace"=>["singleton(::Rails::Engine)",common],
 "table_name_prefix"=>["::String",common+%w[reload]],
 "use_relative_model_naming?"=>["true",common],
 "railtie_helpers_paths"=>["::Array[::String]",common+%w[missing paths]],
 "railtie_routes_url_helpers"=>["::Module",common+%w[missing routes lazy cache]]}
src=File.read(base+"/action_text.rbs")
applied=[]
rules.each do |name,(result,deps)|
  method=ns["defined_methods"].select{|m|m["name"]==name && m["singleton"] && m["visibility"]=="public"}
  raise unless method.one? && ns["gem_methods"].include?("self."+name)
  next if hold.intersect?(deps+%w[all lookup])
  row=src.lines.find{|l|l.include?("def self.#{name}:") && l.end_with?("} -> untyped\n")} or raise
  src.sub!(row,row.sub("} -> untyped","} -> "+result))
  applied<<name
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/action_text.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:boot,revision:revision,sources:keys.zip(pins),rules:rules,applied:applied,held:hold,
 requires:{lookup:"ordinary pinned bodies, no prior respond_to? collision or later override",
 isolate:"engine class captures self in isolated namespace",reload:"both initial and ActiveRecord load-hook bodies interpolate String",
 missing:"concrete Railtie forwards to instance via public_send",paths:"existent filters expanded strings",
 routes:"both truthiness branches return generated Module",lazy:"super.tap preserves module after singleton prepend",
 html:"both HTML4 and HTML5 constants denote classes",cache:"no alien cache writers or changed constants"},
 verified:false,rename:false}))
