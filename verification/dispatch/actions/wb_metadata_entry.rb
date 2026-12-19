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
sites=[]
paths.grep(/^app\//).each do |path|
  File.foreach(root+"/"+path).with_index(1){|l,i|sites<<[path,i] if l.include?("ClientMetadataDocument.new")}
end
raise unless sites==[["app/models/oauth/client/metadata_document.rb",48]]
raise unless File.read(base+"/oauth/client.rbs").include?("def uid: () -> ::String?")
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
def update(out,file,pattern,edits)
  path=out+"/oauth/"+file+".rbs"
  sig=File.read(path)
  rows=sig.lines.grep(pattern)
  raise unless rows.one?
  row=rows.first.dup
  edits.each{|from,to|raise unless row.sub!(from,to)}
  sig.sub!(rows.first,row)
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
guard=ENV["GUARD"]=="1"
if guard
  schema="db/schema.rb"
  raise unless system("git","-C",root,"diff","--quiet","HEAD","--",schema)
  table=File.read(root+"/"+schema).split(%q{create_table "oauth_clients",}).fetch(1).split("create_table").first
  raise unless table.include?(%q{t.string "uid", null: false})
  schema_hash=Digest::SHA256.file(root+"/"+schema).hexdigest
end
url_type=guard ? "::String" : "::String?"
unless hold.include?("entry")
  update(out,"client_metadata_document",/^  def initialize:/,{"untyped url"=>url_type+" url"})
  update(out,"client_metadata_document",/^  def url:/,{/untyped$/=>url_type}) unless hold.include?("writer")
end
strong=ENV["NO_ROLLBACK"]=="1"
if strong
  update(out,"device_grant/redemption",/^  def redeem!:/,{/\]\?$/=>"]"})
  update(out,"tokens_controller",/^  private def token_response:/,{"AccessToken?"=>"AccessToken","RefreshToken?"=>"RefreshToken"})
end
File.write(out+".json",JSON.pretty_generate({boot:,guard:,schema_hash:,sites:,hold:,strong:,verified:false,rename:false,
 assumptions:["closed app constructors, guard arm requires URL predicate, persisted non-null uid or initialized String, no subsequent writer; otherwise optional string, unchanged reader and no reflective writes",
 "strong arm only: no swallowed rollback across full transaction including callbacks and adapter"]}))
