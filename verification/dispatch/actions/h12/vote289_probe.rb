require "json"
require "prism"
require_relative "inputs238"
src=Inputs238.read(ARGV.fetch(0),"verify230").first
class Vote
  STORY_REASONS={"O"=>"Off-topic"}.freeze
  def self.on(**kw) = throw(:hit,kw)
end
class Story
  def is_gone? = false
  def is_flaggable?(user) = true
end
class Comment; end
class User
  def is_new? = false
end
class Host
  attr_accessor :params, :story
  def initialize(obj)
    @user=User.new
    @params={reason:"O"}
    @obj=obj
  end
  def find_story = @obj
  def render(**) = nil
  def run(action) = catch(:hit){public_send(action)}
end
[[Host,"controllers/stories_controller",%i[unvote upvote flag]],[User,"models/user",[:can_flag?]]].each do |klass,path,names|
  tree=Prism.parse(src.fetch("app/#{path}.rb")).value
  names.each{|name|klass.class_eval(tree.breadth_first_search{|n|Prism::DefNode===n && n.name==name}.slice)}
end
arr=[]
def arr.is_gone? = false
h=Host.new(arr)
raise unless h.run(:unvote)[:story]==arr && h.run(:flag).nil?
begin
  h.run(:upvote)
  raise
rescue NoMethodError=>e
  raise unless e.name==:subhead?
end
def arr.subhead? = false
raise unless h.run(:upvote)[:story]==arr
s=Story.new
h=Host.new(s)
raise unless h.run(:flag)=={story:s,user:h.instance_variable_get(:@user),reason:"O",vote:-1}
s.define_singleton_method(:is_flaggable?){|_|h.params[:reason]=[];h.story=arr;true}
raise unless h.run(:flag).values_at(:reason,:story)==[[],arr]
puts "guard and mutation controls passed"
