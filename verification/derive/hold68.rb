require "json"
require "digest"
require "rbs"
root,prior,out=ARGV
sha=->(p){ Digest::SHA256.file(p).hexdigest }
controller="#{root}/app/controllers/stories_controller.rb"
raise unless sha.call(controller)=="cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
raise unless sha.call("#{root}/app/controllers/concerns/story_finder.rb")=="999c294a5b356e7e17ec07c9634d74b877aeae4facafd47025ae6817267dfb6b"
lines=File.readlines(controller)
raise unless lines[434,19]==lines[497,19] && lines[451].strip=="return"
input="#{prior}/conditional.rbs"
stats=JSON.parse(File.read("#{prior}/projection.json"))
raise unless stats.fetch("sha").last==sha.call(input)
sig=[[68,"::Story?"]]
raise unless stats.fetch("signatures").count(sig)==1 && stats.fetch("slots").count(68)==1
src=File.read(input)
part="module ::StoryFinder\n  def find_story: () -> ::Story?\nend\n"
raise unless src.scan(part).size==1
dst=src.sub(part,"")
read=->(s){RBS::Parser.parse_signature(s).last.map { _1.location.source }}
raise unless read.call(dst)==read.call(src)-[part.chomp]
Dir.mkdir(out)
path="#{out}/conditional.rbs"
File.write(path,dst)
stats["methods"]-=1
stats["slots"].delete(68)
stats["signatures"].delete(sig)
stats["held_for_guard"]=[68]
stats["sha"][-1]=sha.call(path)
File.write("#{out}/projection.json",JSON.generate(stats))
p [stats["methods"],stats["slots"].size,stats["sha"].last]
