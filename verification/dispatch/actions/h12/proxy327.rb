require "active_record"
require "digest"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Schema.verbose=false
ActiveRecord::Schema.define do
  create_table(:users)
  create_table(:tags)
  create_table(:tag_filters){|t|t.integer :tag_id;t.integer :user_id}
end
class Tag < ActiveRecord::Base; end
class TagFilter < ActiveRecord::Base
  belongs_to :tag
  belongs_to :user
end
class User < ActiveRecord::Base
  lines=File.readlines("tmp/full1526a/app/models/user.rb")
  raise unless lines[15].include?("has_many :tag_filters") && lines[20].include?("dependent: :delete_all")
  class_eval(lines[15..20].join)
end
class Caller327
  lines=File.readlines("tmp/full1526a/app/helpers/application_helper.rb")
  start=lines.index{|l|l.include?("def filtered_tags")}
  finish=(start+1...lines.size).find{|i|lines[i]=="  end\n"}
  class_eval(lines[start..finish].join)
  def initialize(user) = @user=user
end
relation=Tag.const_get(:ActiveRecord_Relation)
v=Caller327.new(User.new).filtered_tags
raise unless v.is_a?(ActiveRecord::Associations::CollectionProxy) && !v.is_a?(relation)
raise unless Tag.where(id:1).is_a?(relation)
p [ActiveRecord::VERSION::STRING,v.class.name,relation.name]
