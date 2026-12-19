require "active_record"
require_relative "lobster_loop"
raise unless ActiveRecord::VERSION::STRING == "8.1.4.1"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db = ActiveRecord::Base.connection
db.create_table(:stories)
db.create_table(:users)
db.create_table(:suggested_titles) do |t|
  t.bigint :story_id,null:false
  t.bigint :user_id,null:false
  t.string :title,limit:150,default:"",null:false
end
class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true
end
class User < ApplicationRecord
end
load "#{ARGV.first}/app/models/suggested_title.rb"
class Story < ApplicationRecord
  has_many :suggested_titles,dependent: :restrict_with_exception
end
node = Prism.parse_file("#{ARGV.first}/app/models/story.rb").value
all = [node]
all.each { |n| all.concat(n.compact_child_nodes) }
Story.class_eval(all.grep(Prism::DefNode).find { |n| n.name == :save_suggested_title_for_user! }.slice)
Story.const_set(:SUGGESTION_QUORUM,LoopProbe::SUGGESTION_QUORUM)
s = Story.create!
u = User.create!
raise unless s.save_suggested_title_for_user!("x",u) == [["x",1]]
pending = s.suggested_titles.build(title:nil)
raise if pending.valid? || pending.persisted?
result = s.save_suggested_title_for_user!("x",u)
p result
raise unless result.include?([nil,1]) && SuggestedTitle.pluck(:title) == ["x"]
s.suggested_titles.reload
raise unless s.save_suggested_title_for_user!("x",u) == [["x",1]]
cached = s.suggested_titles.to_a.first
cached.title = nil
raise unless s.suggested_titles.first.title.nil?
raise unless s.save_suggested_title_for_user!("x",u) == [[nil,1]] && SuggestedTitle.pluck(:title) == ["x"]
