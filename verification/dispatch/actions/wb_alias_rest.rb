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
tag=ENV.fetch("TAG","")
sha="e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1"
hold<<"render" unless File.file?(tag) && Digest::SHA256.file(tag).hexdigest==sha
sites=[]
paths.grep(/\.rb$/).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:new && n.receiver&.slice=="MarkdownRenderer"
      raise unless n.arguments.arguments.one? && n.arguments.arguments.first.slice=="ActionText::Markdown::DEFAULT_RENDERER_OPTIONS"
      sites<<[file,n.location.start_line]
    end
    false
  end
end
raise unless sites==[["lib/markdown_renderer.rb",7]]
tree=Prism.parse_file(root+"/lib/rails_ext/action_text_markdown.rb")
flags=tree.value.breadth_first_search{|n|Prism::ConstantWriteNode===n && n.name==:DEFAULT_RENDERER_OPTIONS}.value
flags=flags.receiver if Prism::CallNode===flags && flags.name==:freeze
raise unless flags.elements.any? && flags.elements.all?{|p|Prism::SymbolNode===p.key && %i[true_node false_node].include?(p.value.type)}
FileUtils.cp_r(base,out)
rules=[["markdown_renderer","initialize","*untyped args","*::Hash[::Symbol, bool] args",%w[flags closed]],
 ["action_text/tag_helper","rich_textarea_tag","} -> untyped","} -> ::String",%w[render primary]],
 ["action_text/tag_helper","rich_text_area_tag","} -> untyped","} -> ::String",%w[render alias]]]
rules.each do |file,name,old,new_type,deps|
  next if hold.intersect?(deps+["all"])
  path=out+"/"+file+".rbs"
  src=File.read(path)
  row=src.lines.find{|l|l.include?("def #{name}:") && l.include?(old)} or raise
  src.sub!(row,row.sub(old,new_type))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,peer:%w[5b713c52 c1c71ab7],tag:sha,sites:sites,rules:rules,held:hold,
 requires:{render:"standard editor and view context with normal String render, including block path",
 primary:"unchanged original method",alias:"alias captured original and was not replaced",
 flags:"no mutation or constant replacement through shared references",closed:"only observed syntactic constructor route, no dynamic alternatives"},
 verified:false,rename:false}))
