require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items){|t|t.string :key}
class Item < ActiveRecord::Base
  self.primary_key="key"
  attribute :score,:integer
end
e=Item.new(key:"abc",score:"09")
e[:id]=12
raise unless e.id=="12" && e.id_for_database=="12" && e.key_for_database=="12"
raise unless e.score_for_database==9
raise unless e.method(:id_for_database).owner==ActiveRecord::AttributeMethods::PrimaryKey
raise unless e.method(:score_for_database).owner.name=="Item::GeneratedAttributeMethods"
class OtherItem < Item
  attribute :score,:string
end
raise unless OtherItem.new(score:9).score_for_database=="9"
