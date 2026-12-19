require "action_controller"
require "front_matter_parser"
require "prism"
require "digest"
require "json"
root,out=ARGV
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb","*.md")
titles=Dir[File.join(root,"app/assets/markdown/demo/*.md")].sort.to_h do |path|
  raise unless String===FrontMatterParser::Parser.parse_file(path)["title"]
  [File.basename(path),Digest::SHA256.file(path).hexdigest]
end
raise unless titles.size==14
edges=[]
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb"], &:read).split("\0")
paths.each do |path|
  tree=Prism.parse_file(File.join(root,path))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && %i[press edit update_without_recording_edit update_and_record_edit].include?(n.name)
      edges<<[path,n.location.start_line,n.name,n.arguments&.arguments&.map(&:type)]
    end
    false
  end
end
[1,"x",nil,false].each do |v|
  permitted=ActionController::Parameters.new(title:v).permit(:title)
  merged={title:"default"}.merge(permitted)
  raise unless merged.keys.size==2 && merged["title"]==v && merged[:title]=="default"
end
raise unless ActionController::Parameters.new(title:Date.today).permit(:title)[:title].is_a?(Date)
File.write(out,JSON.pretty_generate({titles:titles,edges:edges,conditional:true,
 requires:"closed app and test entries, stable parser and assets, ordinary HTTP scalar domain only, no post-merge changes; permit alone does not exclude Date"}))
p edges.map{|r|r[2]}.tally
