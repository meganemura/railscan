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
gem_sha=Digest::SHA256.file(ARGV.fetch(4)).hexdigest
raise unless gem_sha=="8ad1889c0355ff4c47174af14edd06d62f45a326da1da6e8a121d59bdcd2e9e9"
raise unless File.read(root+"/Gemfile.lock").include?("redcarpet (3.6.0)")
rules=[
 ["header","untyped text","::String text",%w[dispatch buffer header]],
 ["header","untyped header_level","::Integer header_level",%w[dispatch header]],
 ["unique_id","untyped text","::String text",%w[dispatch buffer header internal]],
 ["unique_id","} -> untyped","} -> ::String",%w[dispatch buffer header internal parameterize then]],
 ["header","} -> untyped","} -> ::String",%w[then internal parameterize dispatch buffer header]],
 ["self.build","} -> untyped","} -> ::Redcarpet::Markdown",%w[factory]]]
%w[url title alt_text].each{|arg| rules<<["image","untyped #{arg}","::String? #{arg}",%w[dispatch image]]}
path="/markdown_renderer.rbs"
rbs=File.read(base+path)
rules.each do |name,from,to,deps|
  next if hold.intersect?(deps)
  raise unless rbs.sub!(/def #{Regexp.escape(name)}: .*$/){|s| s.sub(from,to) or raise}
end
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+path,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,gem_sha:,rules:,hold:,verified:false,rename:false,
  requires:["reviewed native entry only; no direct or reflective callers","rc_render.c:49,72,220 nullable buffer conversion and level Integer","markdown.c both header paths parse into valid work buffers","rc_markdown.c new returns allocated Markdown","private argument unchanged, String parameterize, Kernel then returns block result"],
  invalidate:"regenerate on source, boot, native build or gem change; HOLD rule inputs"}))
