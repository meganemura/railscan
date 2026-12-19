require "active_record"
require "sqlite3"
require "digest"
file = "#{ARGV.fetch(0)}/app/controllers/concerns/story_finder.rb"
raise unless Digest::SHA256.file(file).hexdigest == "999c294a5b356e7e17ec07c9634d74b877aeae4facafd47025ae6817267dfb6b"
load file
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
db.create_table(:topics)
db.create_table(:stories) { |t| t.string :short_id; t.integer :topic_id }
class Story < ActiveRecord::Base
  belongs_to :topic, optional: true
  attr_accessor :current_vote
end
class Topic < ActiveRecord::Base
end
class Vote
  def self.find_by(**) = nil
end
class Host
  include StoryFinder
  attr_accessor :params
  def initialize(admin)
    @user = admin
  end
  def clear
    @user = nil
  end
end
admin = Object.new
def admin.is_admin? = true
item = Story.create!(short_id: "abc")
h = Host.new(admin)
h.params = {id: item.id}
raise unless h.find_story == item
h.params = {id: [item.id]}
begin
  h.find_story
  raise "array unexpectedly returned"
rescue NoMethodError => e
  raise unless e.name == :id && e.receiver == [item]
end
h.clear
raise unless h.find_story.nil?
h.params = {id: ["abc"]}
raise unless h.find_story == item
unstable = Object.new
h = Host.new(unstable)
unstable.define_singleton_method(:is_admin?) { h.clear; true }
h.params = {id: [item.id]}
raise unless h.find_story == [item]
