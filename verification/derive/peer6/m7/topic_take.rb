require_relative "forward_catalog"
require "active_support/core_ext/object/blank"
app,rbs,out=ARGV
FileUtils.mkdir_p(out)
topics=pin("#{app}/app/models/topic.rb","2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79")
stories=pin("#{app}/app/models/story.rb","5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa")
schema=pin("#{app}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
raise unless stories.include?("belongs_to :topic, optional: true") &&
  schema.split('create_table "stories"').last.split("  end").first.include?('t.integer "topic_id"')
def collect_nodes(source)
  t=Prism.parse(source)
  raise unless t.success?
  nodes=[t.value]
  nodes.each { |n| nodes.concat(n.compact_child_nodes) }
  nodes
end
calls=Dir["#{app}/app/**/*.rb"].sort.flat_map do |file|
  collect_nodes(File.binread(file)).grep(Prism::CallNode).filter_map do |n|
    [file.delete_prefix("#{app}/"),n.location.start_line,n.slice] if n.name==:take
  end
end
p calls
def install(target,code,methods)
  ns=collect_nodes(code).grep(Prism::DefNode)
  methods.each do |name|
    found=ns.select { |n| n.name==name }
    raise unless found.one?
    target.class_eval(found.first.slice)
  end
end
class Story
  attr_accessor :topic,:topic_change_action
  def id = 21
  def topic_id = 2
  def editor = nil
  def save! = true
end
class Topic
  attr_accessor :headline_id,:rows
  def initialize(headline:nil)
    @headline_id=42
    @rows=[]
  end
  def id = 1
  def transaction = yield
  def stories = self
  def excluding(*) = self
  def order(*) = self
  def to_a = rows
  def new_record? = false
  def destroy! = self
  def update_cached_columns = []
  def bust_comment_redirect_cache(*) = []
  def merged_into_action = "merge"
end
install(Story,stories,[:subhead?])
install(Topic,topics,[:merge!,:unmerge!,:take])
module Observe
  def take(story,action)
    before=story.topic
    result=super
    raise unless result.equal?(before) && story.topic.equal?(self) && story.topic_change_action.nil?
    Thread.current[:takes] << [action,result.nil? ? "nil" : "Topic"]
    result
  end
end
Topic.prepend(Observe)
Thread.current[:takes]=[]
[:merge!,:unmerge!].product([21,42]).each do |name,id|
  story=Story.new
  story.topic=Topic.new
  story.topic.headline_id=id
  Topic.new.public_send(name,story)
end
p Thread.current[:takes]
raise unless calls.map { |f,l,_| [f,l] }.sort==[160,173].map { |n| ["app/models/topic.rb",n] }
raise unless Thread.current[:takes].map(&:last)==["Topic"]*3
class Update
  def initialize(story,replacement)
    @story,@replacement=story,replacement
  end
  def update(topic:)
    @story.topic=@replacement
    true
  end
end
[Topic.new,nil].each do |replacement|
  story=Story.new
  story.topic=Topic.new
  story.topic.headline_id=story.id
  story.topic.rows=[Update.new(story,replacement)]
  begin
    Topic.new.merge!(story)
    raise if replacement.nil?
  rescue NoMethodError => e
    raise unless replacement.nil? && e.receiver.nil? && e.name==:destroy!
  end
end
raise unless Topic.new.take(Story.new,"direct").nil?
raise unless Thread.current[:takes].map(&:last)==["Topic"]*4+["nil"]*2
full=pin(rbs,"7de0500b8a0345417a0107180144a25c1b2bca9faef1f7c06cc2d3b949254f7b")
def readback(source)
  RBS::Parser.parse_signature(source).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [d.name.to_s,m.kind,m.name,m.visibility,branches(m)] }
  end
end
decl="def take: (::Story, ::String) -> (::Topic | nil)"
raise unless full.scan(decl).one?
path="#{out}/closed_world_only.rbs"
File.write(path,full.sub(decl,"def take: (::Story, ::String) -> ::Topic"))
old=readback(full)
fresh=readback(File.read(path))
delta=old.zip(fresh).reject { |a,b| a==b }
raise unless old.size==fresh.size && delta.one? && delta.first.last==["::Topic",:instance,:take,nil,["(::Story, ::String) -> ::Topic"]]
p delta
File.write("#{out}/probe.json",JSON.generate([calls,Thread.current[:takes],delta]))
