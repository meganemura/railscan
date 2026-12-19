require "active_record"
require "sqlite3"
require "prism"
require_relative "inputs238"
load File.join(__dir__,"route264.rb")
root=ARGV.fetch(0)
sources=Inputs238.read(root,"verify230").first
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:topics)
db.create_table(:stories){|t|t.string :short_id;t.integer :topic_id}
db.create_table(:comments){|t|t.string :short_id;t.integer :story_id}
class Topic < ActiveRecord::Base;end
class Story < ActiveRecord::Base
  belongs_to :topic
  attr_accessor :current_vote
end
class Comment < ActiveRecord::Base
  belongs_to :story
  attr_accessor :current_vote,:vote_summary,:current_reply
end
class Vote
  def self.find_by(**) = nil
  def self.where(**) = []
  def self.comment_vote_summaries(*) = {}
end
class User265
  def is_admin? = true
  def id = 1
  def ids_replied_to(*) = []
end
story=Story.create!(id:7,short_id:"abc",topic:Topic.create!)
Comment.create!(id:7,short_id:"abc",story:)
%w[story comment].each do |key|
  file=key=="story" ? "app/controllers/concerns/story_finder.rb" : "app/controllers/comments_controller.rb"
  node=Prism.parse(sources.fetch(file)).value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s=="find_#{key}"}
  Capture264.class_eval(node.slice,file,node.location.start_line)
end
class Capture264
  def params
    @reads+=1 if @reads
    @user=nil if @reads==@clear_at && @clear_at
    super
  end
  def probe
    @user=User265.new
    @reads=0
    @clear_at=request.get_header("probe.clear")
    result=controller_path=="comments" ? find_comment : find_story
    render plain: result.class.name
  rescue NoMethodError=>e
    raise unless e.receiver.is_a?(Array) && e.name==:id
    render plain: "Array#id missing"
  end
end
data=JSON.parse(File.read("#{root}/route264.json"))
router=Router264
raise unless router
counts=Hash.new(0)
data["out"].each do |row|
  slug,action,_,story_id=row["actual"].first
  slug.camelize.concat("Controller").constantize.alias_method(action,:probe)
  [nil,2,3].product([false,true]).each do |clear,override|
    env=Rack::MockRequest.env_for(row["url"].sub("abc123","7")+(override ? "?id[]=7&story_id=z" : "?id[]=7"),method:row["verb"])
    env["probe.clear"]=clear
    code,_,body=router.call(env)
    text=+""
    body.each{|s|text<<s}
    body.close if body.respond_to?(:close)
    expected=if story_id
      clear==2 ? "Array" : "Array#id missing"
    elsif slug=="mod/stories" && clear==2 && !override
      "NilClass"
    else
      slug=="comments" ? "Comment" : "Story"
    end
    raise [row,clear,code,text].inspect unless code==200 && text==expected
    counts[[override,clear,text]]+=1
  end
end
p counts
