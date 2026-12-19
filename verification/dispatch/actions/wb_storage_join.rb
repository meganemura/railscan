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
requirement=JSON.parse(File.read(full+"/facts.json")).dig("libraries","loaded")
raise unless requirement.include?("net-http")
library=File.join(Gem.loaded_specs.fetch("rbs").full_gem_path,"stdlib/net-http/0/net-http.rbs")
raise unless File.read(library).include?("def self.start:")
writes=[]
paths.grep(/\.rb$/).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:http=
      raise unless n.receiver.slice=="Oauth::ClientMetadataDocument"
      writes << [file,n.message_loc.start_line,n.arguments.arguments.first.slice]
    elsif Prism::CallNode===n && n.name==:mattr_accessor && n.arguments&.arguments&.first&.slice==":http"
      writes << [file,n.message_loc.start_line,n.arguments.arguments.last.elements.first.value.slice]
    end
    false
  end
end
raise writes.inspect unless writes.map { _1.drop(1) }==[[30,"Net::HTTP"],[37,"@fake_http"],[42,"Net::HTTP"]]
FileUtils.cp_r(base,out)
path=out+"/oauth/client_metadata_document.rbs"
src=File.read(path)
bound="(singleton(::Net::HTTP) | ::ClientMetadataDocumentTestHelper::FakeHttp)"
blocked=hold.intersect?(%w[closure macro default setup teardown])
unless blocked
  ["","self."].each do |prefix|
    name="def #{prefix}http"
    reader="#{name}: () ?{ (?) -> untyped } -> "
    unless prefix.empty? && hold.include?("instance_read")
      raise unless src.sub!(reader+"untyped",reader+bound)
    end
    raise unless src.sub!(name+"=: [Value]",name+"=: [Value < #{bound}]")
  end
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,library:Digest::SHA256.file(library).hexdigest,
  writes:writes,bound:bound,held:hold,blocked:blocked,
  requires:"standard mattr storage, closed writers including subclasses, fixture creation dominates setup, no reflection",
  invalidation:"on uncertain write retract both reads and writer bounds, preserve identity only under stable macro",
  unknown:"no phase-specific narrowing after teardown or reload",verified:false,rename:false}))
