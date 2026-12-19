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
hold |= ["all"] unless %w[local kernel].include?(ENV["OWNER"])
file="app/models/embed_provider.rb"
tree=Prism.parse_file(File.join(root,file))
raise unless tree.success?
sites=[]
tree.value.breadth_first_search do |n|
  if Prism::CallNode===n && n.name==:Array
    raise if n.receiver || n.arguments.arguments.size!=1
    sites<<n.location.start_line
  end
  false
end
raise unless sites.sort==[171,177,191,214]
raise unless File.read(root+"/app/models/account.rb").include?("serialize :embed_providers, coder: JSON")
src=File.read(base+"/embed_provider.rbs")
rules={"build"=>"entries","normalize_config"=>"entry"}
applied=[]
unless hold.intersect?(%w[all closed decoder mutation kernel])
  # Research carrier only: specialize inherited Kernel.Array for these three
  # singleton sites. Never infer an app owner or a rename target from it.
  if ENV["OWNER"]=="kernel"
    src << "\nmodule ::Kernel\n  private def Array: (::document_value) -> ::Array[::document_value]\n                   | ...\nend\n"
  elsif !hold.include?("adapter")
    src.sub!(/^class ::EmbedProvider.*$/){|row|row+"\n  private def self.Array: (::document_value) -> ::Array[::document_value]\n                         | ..."} or raise
  end
  rules.each do |name,arg|
    next if hold.include?(name)
    key="def self.#{name}: (untyped #{arg})"
    raise unless src.sub!(key,key.sub("untyped","::document_value"))
    applied<<name
  end
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/embed_provider.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:boot,sites:sites.sort.take(3),held:hold,owner:ENV["OWNER"],applied:applied,
 requires:{closed:"pinned private calls and standard lookup",decoder:"fresh standard JSON read, no dirty values or extended conversions",
 mutation:"stable recursively decoded values",kernel:"nil to empty, arrays unchanged, hash to arrays of document pairs, scalars boxed",
 adapter:"checker-only inherited specialization, not an app definition; real owner Kernel"},
 verified:false,rename:false}))
