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
edges=paths.flat_map do |path|
  File.readlines(root+"/"+path).each_with_index.filter_map do |line,i|
    [path,i+1] if line.match?(/\bsafe_markdown_attribute\b/)
  end
end
raise unless edges==[["app/controllers/action_text/markdown/uploads_controller.rb",9],
  ["lib/rails_ext/action_text_has_markdown.rb",30],["lib/rails_ext/action_text_tag_helper.rb",5]]
sources=["/sections_controller.rbs","/action_text/tag_helper.rbs"]
req,tag=sources.map { |file| File.read(base+file) }
raise unless req.include?("type request_value = ") && tag.match?(/def markdown_area: .*::Symbol name/)
file="/action_text/has_markdown.rbs"
src=File.read(base+file)
if hold.empty?
  raise unless src.sub!("safe_markdown_attribute: (untyped name)", "safe_markdown_attribute: ((::Symbol | ::request_value) name)")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate(boot:boot,edges:edges,hold:hold,
  dependencies:sources.to_h { |f| [f,Digest::SHA256.file(base+f).hexdigest] },
  requires:["closed direct calls, stable concern lookup and ordinary request values without injected objects",
    "builder forwards symbol unchanged; request lookup includes absent, nested, and exceptional inputs"],
  verified:false,rename:false))
