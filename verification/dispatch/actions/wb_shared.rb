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
inputs={
 "page"=>["Page","preview_renderer",%w[instance singleton],"::Redcarpet::Markdown"],
 "action_text/markdown"=>["ActionText::Markdown","renderer",%w[instance],"(::Redcarpet::Markdown | (^() -> ::Redcarpet::Markdown))"],
 "oauth/client_metadata_document"=>["Oauth::ClientMetadataDocument","http",%w[instance singleton],"untyped"]}
FileUtils.cp_r(base,out)
ledger=[]
inputs.each do |file,(owner,name,kinds,bound)|
  path=out+"/"+file+".rbs"
  src=File.read(path)
  decl=RBS::Parser.parse_signature(src).last.find { |d| RBS::AST::Declarations::Class===d && d.name.to_s=="::"+owner }
  methods=decl.members.grep(RBS::AST::Members::MethodDefinition)
  edits=[]
  kinds.each do |kind|
    select=->(n){ methods.select { |m| m.kind.to_s==kind && m.name.to_s==n } }
    readers=select[name]
    writers=select[name+"="]
    raise unless readers.one? && readers.first.location.source.end_with?(" -> "+bound) && writers.one?
    loc=writers.first.location
    old="(untyped val) ?{ (?) -> untyped } -> untyped"
    raise unless loc.source.end_with?(old)
    # A readable storage invariant must constrain the write even when the
    # body itself returns the argument unchanged for every Ruby value.
    type=case bound
    when "untyped" then "[Value] (Value val) ?{ (?) -> untyped } -> Value"
    when /^::/ then "[Value < #{bound}] (Value val) ?{ (?) -> untyped } -> Value"
    else "(#{bound} val) ?{ (?) -> untyped } -> #{bound}"
    end
    held=hold.intersect?(["writer",name,kind])
    ledger << {owner:owner,kind:kind,name:name,bound:bound,type:type,held:held}
    edits << [loc,loc.source.sub(old,type)] unless held
  end
  edits.sort_by { |loc,_| -loc.start_pos }.each { |loc,text| src[loc.start_pos...loc.end_pos]=text }
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,ledger:ledger,
  assumes:["standard shared variable accessor expansion, no override or prepend","all writers preserve the stated reader invariant"],
  unknown:"HTTP readers held: open setter and no local Net::HTTP declaration",
  invalidate:"withdraw identity on method replacement, all related readers on new write outside bound, recheck shared descendants",
  verified:false,rename:false}))
