require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items)
class Item < ActiveRecord::Base; end
empty = Item.none
raise unless empty && empty.each { raise } == []
raise unless empty.each { raise }.is_a?(Array)
raise unless (empty || raise).equal?(empty)
a = [Item.new]
raise unless a.each { nil }.equal?(a)
