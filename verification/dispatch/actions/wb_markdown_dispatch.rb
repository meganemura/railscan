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
facts=JSON.parse(File.read(full+"/facts.json"))
associations=facts["models"].flat_map do |m|
  m["associations"].filter_map do |a|
    [m["name"],a["name"],a["macro"],a["model"]] if a["name"].start_with?("markdown_")
  end
end
raise unless associations==[["Page","markdown_body","has_one","ActionText::Markdown"]]
page=File.read(base+"/page.rbs")
raise unless page.include?("def markdown_body: () -> ::ActionText::Markdown?")
raise unless page.match?(/def build_markdown_body: .* -> ::ActionText::Markdown$/)
parent=JSON.parse(File.read(base+".json"))
raise unless parent["boot"]==boot && !parent["hold"].include?("factory")
rules=[
 ["page","body","::ActionText::Markdown",%w[dsl association build]],
 ["page","body?","bool",%w[dsl association present]],
 ["page","preview_renderer","::Redcarpet::Markdown",%w[factory shared]],
 ["page","self.preview_renderer","::Redcarpet::Markdown",%w[factory shared]],
 ["action_text/has_markdown","safe_markdown_attribute","::ActionText::Markdown?",%w[dsl association build reflect dispatch]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,type,needs|
  next if hold.intersect?(needs)
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/^  def #{Regexp.escape(name)}: .*$/){|s|s.sub("} -> untyped","} -> "+type) or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".json",JSON.pretty_generate({boot:,associations:,rules:,hold:,verified:false,rename:false,
  requires:["reviewed DSL expansion and stable Page methods","normal builder returns model, present? boolean","complete reflection inventory, canonical String/Symbol name matches public_send, no alternate dispatch","shared initialized factory, no writes via subclasses, instance or mass assignment"],
  unknown:"external name not narrowed; failed reflection returns nil; setter arguments unresolved",
  invalidate:"regenerate after changes to source, boot, receiver closure, native factory or associations"}))
