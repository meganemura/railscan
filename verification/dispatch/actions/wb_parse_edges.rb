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
path="app/models/oauth/client_metadata_document.rb"
parsed=Prism.parse_file(root+"/"+path)
raise unless parsed.success?
sites=[]
parsed.value.breadth_first_search do |n|
  if n.is_a?(Prism::CallNode) && !n.receiver && %i[parse download grants_authorization_code? public_client?].include?(n.name)
    sites<<[n.name,n.location.start_line]
  end
  false
end
raise unless sites.map(&:first).sort==%i[download grants_authorization_code? parse public_client?]
rel="/oauth/client_metadata_document.rbs"
sig=File.read(base+rel)
raise unless sig.match?(/^  private def download: .* -> ::String$/)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
unless hold.include?("download")
  raise unless sig.sub!("def parse: (untyped body)","def parse: (::String body)")
end
unless hold.include?("json")
  value="::String | ::Integer | ::Float | bool | nil | ::Array[::document_value] | ::Hash[::String, ::document_value]"
  sig="type document_value = #{value}\n"+sig
  hash="::Hash[::String, ::document_value]"
  raise unless sig.sub!(/(private def parse: .* -> )::Hash\[untyped, untyped\]$/){$1+hash}
  %w[public_client? grants_authorization_code?].each do |name|
    raise unless sig.sub!("def #{name}: (untyped metadata)","def #{name}: (#{hash} metadata)")
  end
end
RBS::Parser.parse_signature(sig)
File.write(out+rel,sig)
File.write(out+".json",JSON.pretty_generate({boot:,path:,sites:,hold:,verified:false,rename:false,
 assumptions:["closed private calls, standard JSON.parse default primitives and String keys",
 "non-Hash and parser failures raise, no mutation before both predicates"]}))
