require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db = ActiveRecord::Base.connection
db.create_table(:boxes)
db.create_table(:links) { |t| t.integer :box_id; t.integer :item_id }
db.create_table(:items)
class Box < ActiveRecord::Base
  has_many :links
  has_many :items, through: :links
end
class Link < ActiveRecord::Base
  belongs_to :box
  belongs_to :item
end
class Item < ActiveRecord::Base; end
Item.create!
[Box.new, Box.create!].each do |box|
  [Item.all, Item.none].each do |r|
    raise unless (box.items = r).equal?(r)
    actual = box.public_send(:items=,r)
    raise unless box.new_record? ? actual.is_a?(Array) : actual.equal?(r)
  end
end
begin
  Box.find_by(id:-1).items = Item.none
  raise
rescue NoMethodError => e
  raise unless e.receiver.nil? && e.name == :items=
end
