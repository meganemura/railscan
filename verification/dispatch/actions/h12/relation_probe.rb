require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:examples)
class Example < ActiveRecord::Base
  scope :outside, -> { where.not(id:nil) }
end
Example.create!
relation=Example.outside.load
raise unless relation.is_a?(ActiveRecord::Relation)
raise unless relation.select("id").is_a?(ActiveRecord::Relation)
raise unless relation.select{true}.map(&:class)==[Example]
raise unless Example.none.first.nil?
raise unless Example.with_recursive(nodes:Example.all).from("nodes").is_a?(ActiveRecord::Relation)
p [relation.class.name,relation.select{true}.class.name]
