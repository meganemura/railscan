require "digest"
require "json"
require "fileutils"
require "rbs"
root,full,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
pins=%w[edit leafable current html_scrubber user].zip(%w[
82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0
68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903
738f5d86e44477aa7930fd5abe04e3681b5d286f7f69c4075420e2e139c28593
27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84
32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3]).to_h
pins.each do |file,sha|
  path="app/models/#{file}.rb"
  raise unless facts["inputs"]["files"][path]==sha && Digest::SHA256.file(root+"/"+path).hexdigest==sha
end
auth="app/controllers/concerns/authentication.rb"
raise unless Digest::SHA256.file(root+"/"+auth).hexdigest=="49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755"
writes={77=>"Oauth::AccessToken#user",81=>"ApiToken#user",155=>"Current#session= -> Session#user"}
blocked=[]
writes.each_value do |source|
  host=source.split(" ").last.split("#").first
  m=facts["models"].find { _1["name"]==host }
  blocked << source unless m["associations"].one? { _1["name"]=="user" && _1["model"]=="User" && !_1["held"] }
end
super_ids=["HtmlScrubber:lookup","Rails::HTML::PermitScrubber","standard initialized tags and attributes"]
plans={
 "keep_node?"=>["html_scrubber","bool",super_ids+["EmbedProvider.allows?","super#keep_node?","allowed_node?"]],
 "scrub_attribute?"=>["html_scrubber","bool",super_ids+["aria/role: false","super#scrub_attribute?"]],
 "destroy_superseded_leafable"=>["edit","(::Page | ::Section | ::Picture | false | nil)",
   ["after_destroy:7 revision?","closed Leafable::TYPES","AR#destroy self or false","nil safe navigation"]],
 "session="=>["current","::User?",["authentication.rb:155","all setter entries Session?","super stores session","Session#user","if absent nil"]],
 "grant_access_to_everyone_books"=>["user","::ActiveRecord::Result",["after_create:17","User#accesses","CollectionProxy#insert_all","ActiveRecord::Result"]]
}
holds={"insert_at_default_position"=>"around_create yield return open","scrub_attributes"=>"super exit open",
 "reindex_all"=>"external class entry and reindex result open","as_json"=>"serializer, open description"}
holds["session="]="held Session#user" if blocked.any? { _1.include?("Session#user") }
changes=plans.reject { |k,(_,_,ids)| holds.key?(k) || ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(file,ret,_)|
  path=out+"/"+file+".rbs"
  text=File.read(path)
  defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    .select { _1.name.to_s==name && _1.kind==:instance }
  raise name unless defs.one? && defs.first.overloads.one?
  loc=defs.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=ret
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:Digest::SHA256.file(full+"/facts.json").hexdigest,pins:,auth:,writes:,blocked:,holds:,plans:,changes:,
 result_axiom:ENV["RESULT_TYPE"]=="1",verified:false,rename:false,assumes:["reviewed source and ordinary parent dispatch; no overriding prepend","callback registration is not exhaustive","Current writers open outside captured entries"]}))
p changes.keys
if ENV["RESULT_TYPE"]=="1" && changes.key?("grant_access_to_everyone_books")
  # Nominal public Rails axiom only. No methods or application signatures.
  File.write(out+"/ar_result.rbs","class ::ActiveRecord::Result < ::Object\nend\n")
end
