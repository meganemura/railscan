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
ref="439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7"
raise unless File.read(root+"/Gemfile.lock").include?("rails/rails.git\n  revision: "+ref)
pins={"gem_version"=>"fd24e94e5510d5688e9affa58397ca8e2f927b01f89aa15586b13a7530dfb4f6",
  "version"=>"e9daed906c47975248cb5cd708379ea90dd65f4ee06637150cb9d94381fb5938",
  "cookies"=>"df80220b37997fde49a3c2a6a7f54df3cbabd469ef5f3b960a2898c7b627086a"}
pins.each { |n,id| raise n unless Digest::SHA256.file("tmp/locked1665/"+n+".rb").hexdigest==id }
def definition(file,name)
  tree=Prism.parse_file(file)
  raise unless tree.success?
  tree.value.breadth_first_search { |n| Prism::DefNode===n && n.name==name && Prism::SelfNode===n.receiver }.body
end
old="tmp/shopbundle/ruby/3.4.0/gems/actionpack-8.1.4.1/lib/action_dispatch/middleware/cookies.rb"
raise unless definition(old,:build).slice==definition("tmp/locked1665/cookies.rb",:build).slice
direct=definition("tmp/locked1665/gem_version.rb",:gem_version).body.fetch(0)
forward=definition("tmp/locked1665/version.rb",:version).body.fetch(0)
raise unless direct.receiver.slice=="Gem::Version" && direct.name==:new && forward.name==:gem_version && !forward.receiver
factory=Gem::Version.method(:new).source_location.first
pins["rubygems"]=Digest::SHA256.file(factory).hexdigest
raise unless pins["rubygems"]=="712bca6acd43c9a6cc226afc65a44cfc38e3eb9737a4b357f734c5e1ed20f519"
FileUtils.cp_r(base,out)
file="/action_text.rbs"
src=File.read(base+file)
unless hold.intersect?(%w[all factory])
  names="module ::Gem\nend\nclass ::Gem::Version\nend\n"
  RBS::Parser.parse_signature(names)
  File.write(out+"/version_names.rbs",names)
  %w[gem_version version].each do |n|
    next if n=="version" && hold.include?("forward")
    raise unless src.sub!(/(def self\.#{n}: .* -> )untyped$/) { $1+"::Gem::Version" }
  end
  RBS::Parser.parse_signature(src)
  File.write(out+file,src)
end
File.write(out+".json",JSON.pretty_generate(boot:boot,ref:ref,pins:pins,hold:hold,
  requires:["unchanged owner and constant lookup, standard RubyGems constructor",
    "cache initially empty or containing only version objects, no foreign writes",
    "forwarder calls same receiver with no overrides"],verified:false,rename:false))
