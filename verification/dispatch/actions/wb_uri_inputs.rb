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
paths.grep(/^(app|lib)\/.*\.rb$/).each do |p|
  parsed=Prism.parse_file(root+"/"+p)
  raise unless parsed.success?
  parsed.value.breadth_first_search do |n|
    if n.is_a?(Prism::CallNode) && %i[allows? normalize_host path_allowed? traversal?].include?(n.name)
      sites<<[p,n.location.start_line,n.name,n.receiver&.slice]
    end
    false
  end
end
p sites
raise unless sites.map{|s|s[1]}.sort==[50,94,214,222,222,246]
sig=File.read(base+"/embed_provider.rbs")
raise unless sig.include?("-> (::URI::HTTPS | nil)") && sig.include?("hosts: ::Array[::String]")
rules=[
 ["allows?","uri","::URI::HTTPS",%w[closed parse]],
 ["normalize_host","host","::String?",%w[closed parse constructor]],
 ["path_allowed?","path","::String?",%w[closed parse]],
 ["traversal?","path","::String",%w[closed parse blank]]]
rules.each do |method,param,type,deps|
  next unless (hold & deps).empty?
  raise unless sig.sub!("def #{method}: (untyped #{param})","def #{method}: (#{type} #{param})")
end
RBS::Parser.parse_signature(sig)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
File.write(out+"/embed_provider.rbs",sig)
File.write(out+".json",JSON.pretty_generate({boot:,sites:,rules:,hold:,verified:false,rename:false,
 assumptions:["closed application calls, class call distinct from instance send",
 "successful HTTPS parse and stable URI accessors, blank short circuit excludes nil",
 "normalized constructor hosts, no untracked calls"]}))
