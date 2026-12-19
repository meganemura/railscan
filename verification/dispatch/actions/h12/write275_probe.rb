require "json"
require "prism"
require "action_controller"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,_,pins=Inputs238.read(root,"verify230")
data=JSON.parse(File.read("#{root}/write274-proof.json"))
raise unless pins==data["pins"]
class Sink275
  attr_accessor :tags_was,:value
  def tags = []
  def attributes=(v)
    @value=v
    :different
  end
end
class Host275
  attr_accessor :story,:story_params
end
path="app/controllers/mod/stories_controller.rb"
node=Prism.parse(sources.fetch(path)).value.breadth_first_search{|n|Prism::DefNode===n&&n.name==:update_story_attributes}
Host275.class_eval(node.slice,path,node.location.start_line)
h=Host275.new
h.story=Sink275.new
h.story_params=ActionController::Parameters.new(name:"a",merge_story_short_id:1).permit(:name,:merge_story_short_id)
v=h.update_story_attributes
raise unless v.equal?(h.story.value) && !v.key?(:merge_story_short_id) && v.permitted?
raise unless h.story.public_send(:attributes=,v)==:different
h.story=[]
begin
  h.update_story_attributes
  raise "unexpected completion"
rescue NoMethodError=>e
  raise unless e.name==:tags
end
h.story=Sink275.new
h.story_params={name:"a"}
raise unless h.update_story_attributes.instance_of?(Hash)
puts "normal assignment identity, explicit writer send, failed receiver, alternate RHS"
