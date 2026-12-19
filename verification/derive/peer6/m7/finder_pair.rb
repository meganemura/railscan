require_relative "forward_catalog"
require "active_record"
require "ostruct"
app,base,out=ARGV
raise unless ActiveRecord::VERSION::STRING=="8.1.4.1"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:topics)
db.create_table(:stories) { |t| t.string :short_id; t.integer :topic_id }
db.create_table(:comments) { |t| t.string :short_id; t.integer :story_id }
class Topic < ActiveRecord::Base; end
class Story < ActiveRecord::Base
  belongs_to :topic, optional:true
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
class Actor
  def id = 1
  def is_admin? = true
  def ids_replied_to(*) = {}
end
class Host
  def initialize(result,at,drop)
    @input,@at,@drop=result,at,drop
    @user=Actor.new
    @reads=0
  end
  def params
    @reads+=1
    if @reads==@at
      @user=nil if @drop
      {id:@input}
    else
      {id:"missing"}
    end
  end
end
files={"concerns/story_finder.rb"=>[:find_story,3,Story,"999c294a5b356e7e17ec07c9634d74b877aeae4facafd47025ae6817267dfb6b"],
       "comments_controller.rb"=>[:find_comment,2,Comment,"5fe2545fd3b8f3ab837f7f2b9c1a91348b1f992dffd014fdb8865fff567955dd"]}
records=[]
story=Story.create!(short_id:"s")
Comment.create!(short_id:"c",story:story)
files.each do |file,(name,at,model,hash)|
  src=pin("#{app}/app/controllers/#{file}",hash)
  ast=Prism.parse(src)
  raise unless ast.success?
  ns=[ast.value]
  ns.each { |n| ns.concat(n.compact_child_nodes) }
  ds=ns.grep(Prism::DefNode).select { |n| n.name==name }
  raise unless ds.one?
  Host.class_eval(ds.first.slice)
  id=model.first.id
  [id,[id],[]].product([false,true]).each do |input,drop|
    result=begin
      value=Host.new(input,at,drop).send(name)
      input==id ? (raise unless model===value) : (raise unless value.is_a?(Array) && value.map(&:id)==input)
      value.class.name
    rescue NoMethodError => e
      raise unless e.receiver.is_a?(Array) && e.name==(model==Story ? :id : :story_id)
      "raises"
    end
    raise unless result==(input==id ? model.name : drop ? "Array" : "raises")
    records << [name,input,drop,result]
  end
end
p records
flags=[false,true]
arms=flags.product(flags,flags,flags).map { |s,k,r,w| {scalar:s,kept:k,stages:[r,w]} }
path="#{out}/profiles.json"
File.write(path,JSON.generate(arms))
log,status=Open3.capture2e("lean","--run","#{__dir__}/FinderPair.lean",path)
raise log unless status.success?
types=JSON.parse(log.lines.last)
raise unless types.size==16 && types.count { |row| row.all? { |t| t.end_with?("?") } }==11
base_src=pin(base,"7de0500b8a0345417a0107180144a25c1b2bca9faef1f7c06cc2d3b949254f7b")
def readback(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [d.name.to_s,m.kind,m.name,m.visibility,branches(m)] }
  end
end
old=readback(base_src)
wide=base_src.dup
["module ::StoryFinder\n  def find_story: () -> ","class ::CommentsController\n  private def find_comment: () -> "].each_with_index do |prefix,i|
  before=prefix+types.last[i]
  raise unless wide.scan(before).one?
  wide.sub!(before,prefix+types.first[i])
end
dest="#{out}/wide.rbs"
File.write(dest,wide)
fresh=readback(File.read(dest))
delta=old.zip(fresh).reject { |l,r| l==r }
raise unless old.size==fresh.size && delta.size==2
raise unless delta.map { |l,r| l.take(4)==r.take(4) && r.first }.sort==["::CommentsController","::StoryFinder"]
p delta
File.write("#{out}/pair.json",JSON.generate([records,types,delta]))
