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
paths.each do |path|
  File.foreach(root+"/"+path).with_index(1) do |line,i|
    sites << [path,i,$1] if line =~ /\b(house_toolbar(?:_file_upload_button|_button)?|has_markdown)\b/
  end
end
calls=sites.reject{|p,_,_|p.start_with?("lib/rails_ext/")}
calls.reject!{|p,i,n|n=="house_toolbar" && p.end_with?("/_form.html.erb","/edit.html.erb")}
p calls
raise unless calls.map(&:last).tally=={"house_toolbar_button"=>7,"house_toolbar_file_upload_button"=>1,"house_toolbar"=>1,"has_markdown"=>1}
rules=[
 ["house_toolbar",nil,"::String",%w[tag]],
 ["house_toolbar_button",nil,"::String",%w[tag]],
 ["house_toolbar_file_upload_button",nil,"::String",%w[tag]],
 ["house_toolbar_button","action","::String",%w[closed]],
 ["house_toolbar_file_upload_button","name","::String",%w[closed defaults]],
 ["house_toolbar_file_upload_button","title","::String",%w[closed defaults]],
 ["has_markdown","name","::Symbol",%w[dsl]]]
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
rules.each do |method,param,type,deps|
  next unless (hold & deps).empty?
  file=method=="has_markdown" ? "has_markdown/class_methods" : "tag_helper"
  path=out+"/action_text/"+file+".rbs"
  sig=File.read(path)
  lines=sig.lines.grep(/^  def #{method}: /)
  raise unless lines.one?
  row=lines.first.dup
  if param
    raise unless row.sub!("untyped "+param,type+" "+param) || row.sub!(param+": untyped",param+": "+type)
  else
    raise unless row.sub!(/untyped$/,type)
  end
  sig.sub!(lines.first,row)
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
File.write(out+".json",JSON.pretty_generate({boot:,rules:,sites:,hold:,verified:false,rename:false,
 assumptions:["stable extension inclusion and ordinary ActionView capture returning String",
 "closed app ERB literal calls and unchanged keyword defaults, no reflective callers",
 "single model DSL entry with symbol literal"]}))
