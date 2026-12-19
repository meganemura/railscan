require "active_record"
require "rbs"
require "digest"
require "ostruct"
dir = ARGV.fetch(0)
source = File.expand_path("verification/targets/lobsters/app/controllers/concerns/story_finder.rb")
raise unless Digest::SHA256.file(source).hexdigest == "999c294a5b356e7e17ec07c9634d74b877aeae4facafd47025ae6817267dfb6b"
require source
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
db.create_table(:stories) { |t| t.string :short_id; t.integer :topic_id }
db.create_table(:topics)
class Topic < ActiveRecord::Base; end
class Story < ActiveRecord::Base
  belongs_to :topic, optional: true
  attr_accessor :current_vote
end
class Vote
  def self.find_by(**) = nil
end
class Probe
  include StoryFinder
  def initialize(id, drop: false, admin: true)
    @id, @drop = id, drop
    @user = OpenStruct.new(is_admin?: admin)
    @reads = 0
  end
  def params
    @reads += 1
    @user = nil if @drop && @reads == 3
    {id: @id}
  end
end
id = Story.create!(short_id: "abc").id
raise unless Probe.new(id).find_story.is_a?(Story)
raise unless Probe.new(id).find_story!.nil?
raise unless Probe.new(id, admin: false).find_story.nil?
begin
  Probe.new(id, admin: false).find_story!
  raise
rescue ActiveRecord::RecordNotFound
end
[[id], []].each do |ids|
  begin
    Probe.new(ids).find_story
    raise
  rescue NoMethodError => e
    raise unless e.name == :id && Array === e.receiver
  end
  raise unless Array === Probe.new(ids, drop: true).find_story
  raise unless Probe.new(ids, drop: true).find_story!.nil?
end
[false,true].repeated_permutation(3) do |scalar,keep,raises|
  file = "#{dir}/finder-#{scalar}-#{keep}-#{raises}.rbs"
  mod = RBS::Parser.parse_signature(File.read(file)).last.last
  raise unless mod.name.to_s == "::StoryFinder"
  types = mod.members.map { |m| [m.name,m.overloads.fetch(0).method_type.to_s] }
  wide = !scalar && (!keep || !raises)
  ty = wide ? "(::Story | ::Array[::Story] | nil)" : "::Story?"
  raise types.inspect unless types == [[:find_story,"() -> #{ty}"],[:find_story!,"() -> nil"]]
end
puts "10 finder probes, 8 RBS projections"
