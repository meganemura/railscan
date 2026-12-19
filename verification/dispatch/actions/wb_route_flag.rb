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
pins={"engine"=>"715d6fbe48cb80281dffe001bc77b1cd82724e19a0bd88b265183487d5bad1b1",
 "routes_helpers"=>"3d113870c0691a0a558538db12be2b6a40661cd6740ce92bf9182695c6b25279",
 "action_controller_railtie"=>"3fbdc7e471710928e34a15c88e40e11aa87e24b6221878dddbd9037d869b9e3b",
 "action_mailer_railtie"=>"2c43ba6f52eb5873bcbdaa87e81edc78ea8d719e4d3495aac5193aaea2a2fc77"}
pins.each { |k,v| raise k unless Digest::SHA256.file("tmp/locked1665/"+k+".rb").hexdigest==v }
raise if paths.any? { |f| File.read(root+"/"+f).match?(/RoutesHelpers\.with|railtie_routes_url_helpers/) }
file="/action_text.rbs"
src=File.read(base+file)
unless hold.any?
  raise unless src.sub!("railtie_routes_url_helpers: (?untyped include_path_helpers)", "railtie_routes_url_helpers: (?bool include_path_helpers)")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate(boot:boot,ref:ref,pins:pins,held:hold,
  sources:{controller:[79,true],mailer:[40,false],default:[484,true]},capture:["routes_helpers",8,14],
  requires:["only pinned Rails hook factories or default omission, no extra gem or direct calls",
    "standard inherited chain and lexical capture, matching namespace responds via generated engine method"],
  verified:false,rename:false))
