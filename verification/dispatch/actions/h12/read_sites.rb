require "json"
require "digest"
require "prism"
out=ARGV.fetch(0)
file="app/controllers/stories_controller.rb"
source=File.read("#{out}/#{file}")
raise unless Digest::SHA256.hexdigest(source)=="cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
proof=JSON.parse(File.read("#{out}/story-proof.json"))
valid=proof["entries"].select{|e|e["valid"]}.map{|e|e.fetch("line")}
sites=[]
comments=valid.include?(346) && ENV["COMMENTS"]=="1"
if comments
  raise unless proof.fetch("proof").any?{|c|c.dig("start","line")==345 && c["method_name"]=="includes" && c["return_type"]=="::Comment::ActiveRecord_Relation"}
end
Prism.parse(source).value.breadth_first_search do |node|
  if Prism::InstanceVariableReadNode===node && node.name==:@story && valid.include?(node.location.start_line)
    parts=[node.location.start_offset,node.name,"::Story"]
    parts<<"::Story::_Unsaved" if node.location.start_line>=578
    parts<<"::_StoryWithThreads" if comments && node.location.start_line==346
    sites<<parts.join("\t")
  end
  if comments && Prism::InstanceVariableReadNode===node && node.name==:@comments && node.location.start_line==346
    sites<<[node.location.start_offset,node.name,"::Comment::ActiveRecord_Relation"].join("\t")
  end
  false
end
raise unless sites.size==valid.size+(comments ? 1 : 0)
contract=<<~RBS
  interface _StoryWithThreads
    def as_json: (with_comments: ::Comment::ActiveRecord_Relation) -> ::Hash[::Symbol, (::String | ::Integer | ::ActiveSupport::TimeWithZone | bool | nil | ::Array[::String?] | ::Comment::ActiveRecord_Relation)]
  end
RBS
File.write("#{out}/sig/dispatch1526.rbs",comments ? contract : "")
File.write("#{out}/reads.tsv",[file,*sites].join("\n")+"\n\n"+source)
p sites
