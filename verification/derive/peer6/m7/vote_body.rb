require_relative "forward_catalog"
app,base,out=ARGV
FileUtils.mkdir_p(out)
class Vote
  attr_accessor :user,:story,:vote,:reason
  def self.where(**) = new
  def first_or_initialize = self
  def user_id = user.id
  def new_record? = false
  def destroy! = self
  def save! = true
  def initialize = @vote=1
end
class User
  def id = 1
  def self.update_counters(*) = nil
end
class Story
  def id = 4
  def user_id = 2
  def update_score_and_recalculate! = [ModNotification.new]
end
class Comment
  attr_accessor :answer
  def id = 5
  def user_id = 2
  def story = Story.new
  def story_id = story.id
  def update_score_and_recalculate! = answer
end
class ModNotification; end
class HotspotIndexJob; end
def nodes(source)
  t=Prism.parse(source)
  raise unless t.success?
  all=[t.value]
  all.each { |n| all.concat(n.compact_child_nodes) }
  all
end
src=pin("#{app}/app/models/vote.rb","b23304fcfdc2b7eda975c7d1fca8a51ee234b3d0d5f8d0294284d50f3600ab77")
defs=nodes(src).grep(Prism::DefNode).select { |n| n.name==:on && n.receiver&.slice=="self" }
raise unless defs.one?
Vote.class_eval(defs.first.slice)
results=[]
[nil,Comment.new].product([nil,Story.new],[false,true],[0,1,-1],[nil,false,HotspotIndexJob.new]).each do |c,s,enabled,v,a|
  c.answer=a if c
  result=begin
    value=Vote.on(comment:c,story:s,vote:v,user:User.new,update_counters:enabled)
    raise if !c && !s
    if !enabled || v==1
      raise unless value.nil?
    elsif c
      raise unless value.equal?(a)
    else
      raise unless Array===value && value.size==1 && ModNotification===value.first
    end
    value.class.name
  rescue NoMethodError => e
    raise unless !c && !s && e.name==:id && e.receiver.nil?
    "raised"
  end
  results << [!!c,!!s,enabled,v,a.class.name,result]
end
p results.map(&:last).tally
sites=Dir["#{app}/app/**/*.rb"].sort.flat_map do |path|
  nodes(File.binread(path)).grep(Prism::CallNode).filter_map do |n|
    next unless n.name==:on && n.receiver&.slice=="Vote"
    raise unless n.arguments.arguments.one? && !n.block
    hash=n.arguments.arguments.first
    raise unless Prism::KeywordHashNode===hash
    args=hash.elements.to_h { |e| [e.key.unescaped,e.value.slice] }
    raise unless args.size==hash.elements.size
    [path.delete_prefix("#{app}/"),Digest::SHA256.file(path).hexdigest,n.location.start_line,n.location.start_offset,n.location.end_offset,args]
  end
end
raise unless sites.size==7
File.write("#{out}/bodies.json",JSON.generate([results,sites]))
p sites.map(&:last)
