require_relative "forward_catalog"
require "prism"
app,root,inventory,facts,out=ARGV
other=JSON.parse(pin(inventory,"b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1")).last
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("models")
fields=models.find{|m|m["name"]=="Oauth::Client"}.fetch("attributes")
raise unless fields.any?{|k|k["name"]=="redirect_uris" && k["type"]=="ActiveRecord::Type::Json"}
pin("#{app}/app/controllers/oauth/clients_controller.rb","75485d21f63d4aef412f3982b4d09a9624b4f7b872fef6da152fa886a463bdfd")
path="app/models/oauth/client.rb"
tree=Prism.parse(pin("#{app}/#{path}","7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890"))
raise unless tree.success?
ns=[tree.value]
ns.each{|n|ns.concat(n.compact_child_nodes)}
calls=ns.grep(Prism::CallNode).select{|n|!n.receiver && n.name==:create!}
n=calls.fetch(0)
raise unless calls.one? && other.include?([path,n.location.start_offset,"create!"])
raise unless n.slice=="create! name: metadata[:client_name].presence, redirect_uris: metadata[:redirect_uris]"
file="sig/oauth/client.rbs"
src=pin("#{root}/#{file}","c1d47dcfdd61515ed32cdc3fcaf4b31200afef460272cfea18cee36db26e4869")
raise unless src.sub!(/^(  def self\.create!: .*?\?redirect_uris: )untyped/){$1+"::oauth_json_value"}
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
File.binwrite("#{out}/#{file}",src)
decls=RBS::Parser.parse_signature(File.read("#{out}/sig/oauth_json_value.rbs")).last
a=decls.fetch(0)
raise unless decls.one? && a.name.to_s=="oauth_json_value" && a.type_params.empty?
b,map=builder(out)
owner="::Oauth::Client"
id=map.fetch(owner)
reader=b.build_instance(id).methods.fetch(:redirect_uris)
raise unless bound(reader,owner) && reader.method_types.map(&:to_s)==["() -> ::oauth_json_value"]
m=b.build_singleton(id).methods.fetch(:create!)
raise unless bound(m,owner)
ts=m.method_types.select{|v| v.type.optional_keywords.any? && v.type.required_keywords.empty? && v.type.required_positionals.empty? && !v.block&.required}
raise unless ts.one?
keys=ts.first.type.optional_keywords
row={name:keys.fetch(:name).type.to_s,redirects:keys.fetch(:redirect_uris).type.to_s,atoms:a.type.types.map(&:to_s)}
bad=row[:atoms].map{|k|row.merge(atoms:row[:atoms]-[k])}
bad << row.merge(name:"::String") << row.merge(redirects:"untyped") << row.merge(redirects:"::Array[::String]")
data="#{out}/schema.json"
File.write(data,JSON.generate([row]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/JsonKeyword.lean",data)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]+[false]*10
p row
