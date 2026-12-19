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
    if n.is_a?(Prism::CallNode) && %i[register malformed_registration_field].include?(n.name)
      sites<<[p,n.location.start_line,n.name,n.receiver&.slice]
    end
    false
  end
end
p sites
raise unless sites==[["app/controllers/oauth/clients_controller.rb",10,:register,"Oauth::Client"],
 ["app/models/oauth/client.rb",61,:malformed_registration_field,nil]]
type="::ActiveSupport::HashWithIndifferentAccess"
raise unless File.read(base+"/oauth/clients_controller.rbs").match?(/^  private def client_metadata: .* -> #{type}$/)
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
sig=File.read(base+"/oauth/client.rbs")
unless hold.include?("entry")
  %w[register malformed_registration_field].each do |name|
    next if name!="register" && hold.include?("private")
    raise unless sig.sub!("def self.#{name}: (untyped metadata)","def self.#{name}: (#{type} metadata)")
  end
end
RBS::Parser.parse_signature(sig)
File.write(out+"/oauth/client.rbs",sig)
File.write(out+".json",JSON.pretty_generate({boot:,sites:,hold:,verified:false,rename:false,
 assumptions:["closed direct registration callers, no reflective or relation calls, stable private dispatch",
 "type is container only; field contents remain unchecked"]}))
