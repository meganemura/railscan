require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
pins={"app/models/oauth/client.rb"=>"7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890",
 "app/controllers/oauth/clients_controller.rb"=>"75485d21f63d4aef412f3982b4d09a9624b4f7b872fef6da152fa886a463bdfd"}
pins.each do |path,d|
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
end
FileUtils.cp_r(base,out)
path=out+"/oauth/client.rbs"
src=File.read(path)
decls=RBS::Parser.parse_signature(src).last
owner="::Oauth::Client"
create=src.lines.grep(/def self\.create!:/)
raise unless create.one? && create.first.strip.end_with?(" -> "+owner)
deps=[pins.values.first,Digest::SHA256.hexdigest(create.first),"scalar create! returns receiver instance",
 "two guards and both RecordInvalid handlers raise","stable class dispatch"]
site=deps+[pins.values.last,"validated redirect_uris array retained through callbacks",
 "no mutation between create! and response","ordinary Hash#compact drops nil only"]
changes={}
unless deps.include?(ENV["REVOKE"])
  edits=[owner,owner+"::ActiveRecord_Relation",owner+"::ActiveRecord_Associations_CollectionProxy"].map do |name|
    decl=decls.find { _1.name.to_s==name }
    defs=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name==:register && _1.kind==(name==owner ? :singleton : :instance) }
    raise unless defs.one? && defs.first.overloads.one?
    raise unless name==owner || defs.first.annotations.any? { _1.string=="forwards_to: ::Oauth::Client.register" }
    loc=defs.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    changes[name]=deps
    [loc.start_pos,loc.end_pos]
  end
  edits.sort.reverse_each { |a,b| src[a...b]=owner }
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
edge={site:[pins.keys.last,11,"registration_response"],candidate:"Oauth::Client#registration_response",
  field:"redirect_uris",type:"::Array[::String]",deps:site,active:!site.include?(ENV["REVOKE"]),
  hold:"other callers can supply invalid JSON; no method-wide narrowing"}
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],changes:,edge:,verified:false,rename:false}))
p [changes.size,edge[:active]]
