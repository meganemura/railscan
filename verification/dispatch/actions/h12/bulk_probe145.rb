require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items) { |t| t.integer :value }
class Item < ActiveRecord::Base; end
[[],[{value:1}]].each do |rows|
  result = Item.transaction { Item.insert_all(rows) if rows.any? }
  raise unless rows.empty? ? result.nil? : ActiveRecord::Result === result
  p result.class
end
raise unless ActiveRecord::Result === Item.insert_all([])
raise unless Item.update_all(value:2)==1 && Item.delete_all==1
raise unless Item.transaction { raise ActiveRecord::Rollback }.nil?
raise unless Item.transaction { break :other } == :other
