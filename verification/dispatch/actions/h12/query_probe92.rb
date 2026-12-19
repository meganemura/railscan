require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items)
class Item < ActiveRecord::Base; end
r = Item.all
raise unless r.merge!(Item.all).equal?(r)
raise unless Item.all.merge!(-> { :other }) == :other
raise unless Item.none.delete_all == 0
a = r.arel
raise unless a.is_a?(Arel::SelectManager) && r.arel_table.is_a?(Arel::Table)
[a.as("x"),a.exists,a.exists.as("x")].zip([Arel::Nodes::TableAlias,Arel::Nodes::Exists,Arel::Nodes::As]).each do |node,klass|
  raise unless node.is_a?(klass) && node.is_a?(Arel::Nodes::Node)
end
Item.create!
node = Item.all.arel.exists
raise unless Item.where(node).count == 1 && Item.where.not(node).count == 0
