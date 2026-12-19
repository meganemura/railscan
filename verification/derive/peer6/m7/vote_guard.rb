require_relative "forward_catalog"
app,out=ARGV
def extract(owner,path,hash,names)
  nodes=[Prism.parse(pin(path,hash)).value]
  nodes.each { |n| nodes.concat(n.compact_child_nodes) }
  names.each do |name|
    ns=nodes.grep(Prism::DefNode).select { |n| n.name==name }
    raise unless ns.one?
    owner.class_eval(ns.first.slice,path,ns.first.location.start_line)
  end
end
class Vote
  STORY_REASONS={"S"=>"Spam"}
  def self.on(story:,**) = Thread.current[:hit]=story
end
class HiddenStory
  def self.hide_story_for_user(*) = nil
end
class Story
  def is_gone? = false
  def subhead? = false
  def is_flaggable?(*) = true
end
class Comment; end
class User
  def is_new? = false
end
class Controller
  def render(**) = nil
  def find_story = @found
  def params = {reason:"S"}
  def run(action,obj)
    @found,@user=obj,User.new
    Thread.current[:hit]=nil
    send(action)
    Thread.current[:hit]
  rescue NoMethodError => e
    raise unless e.name==:subhead? && e.receiver.equal?(obj)
    nil
  end
end
actions=%i[unvote upvote flag]
extract(User,"#{app}/app/models/user.rb","16190541aabeb5878a858240f672916995dc608d4d88dc4f23b75420e009c304",[:can_flag?])
extract(Controller,"#{app}/app/controllers/stories_controller.rb","cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd",actions)
log,status=Open3.capture2e("lean","--run","#{__dir__}/VoteGuard.lean")
raise log unless status.success?
matrix=log.lines.grep(/^\[/).map { |l| JSON.parse(l) }
raise unless matrix.size==8
[false,true].repeated_permutation(3).with_index do |(sub,kinds,stable),i|
  ary=[]
  def ary.is_gone? = false
  ary.define_singleton_method(:subhead?) { false } unless sub
  unless kinds
    ary.define_singleton_method(:is_a?) { |k| k==Story }
    ary.define_singleton_method(:is_flaggable?) { |_| true }
  end
  actions.each_with_index do |action,j|
    raise unless Story===Controller.new.run(action,Story.new)
    reaches=Controller.new.run(action,ary).equal?(ary)
    raise unless matrix[i][j]==(stable && !reaches)
  end
end
File.write("#{out}/guard.json",JSON.generate(matrix))
puts "24 guard combinations, 2/3 story arguments recovered"
%i[upvote flag].each do |action|
  ctrl=Controller.new
  story=Story.new
  other=[]
  hook=action==:upvote ? :subhead? : :is_flaggable?
  story.define_singleton_method(hook) do |*|
    ctrl.instance_variable_set(:@story,other)
    action==:flag
  end
  raise unless ctrl.run(action,story).equal?(other)
end
puts "2 target replacement counterexamples"
