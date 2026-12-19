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
writers=[]
paths.grep(/^(app|config)\/.*\.rb$/).each do |path|
  File.foreach(root+"/"+path).with_index(1){|line,i|writers<<[path,i] if line.match?(/\.git_revision\s*=(?!=)/)}
end
raise unless writers==[["config/initializers/version.rb",2]]
rules=[
 ["uploaded_files","uploaded_file?","bool",%w[is_a]],
 ["version_headers","set_version_headers","::String?",%w[env assignment]]]
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
rules.each do |file,name,type,deps|
  next unless (deps & hold).empty?
  path=out+"/"+file+".rbs"
  sig=File.read(path)
  rows=sig.lines.grep(/^  private def #{Regexp.escape(name)}: /)
  raise unless rows.one? && rows.first.end_with?(" -> untyped\n")
  sig.sub!(rows.first,rows.first.sub(/untyped$/,type))
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
File.write(out+".json",JSON.pretty_generate({boot:,writers:,rules:,hold:,verified:false,rename:false,
 assumptions:["standard is_a? dispatch for ordinary inputs",
 "initializer loaded, no indirect config override, ENV lookup String or nil",
 "normal element assignment returns RHS independent of setter result"]}))
