require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db=ActiveRecord::Base.connection
db.create_table(:parents)
db.create_table(:events) { |t| t.integer :parent_id; t.string :name }
class Parent < ActiveRecord::Base
  has_many :events
end
class Event < ActiveRecord::Base; end
proxy=Parent.create!.events
raise unless ActiveRecord::Result.superclass==Object
[[],[{name:"a"}]].each { |rows| raise unless proxy.insert_all(rows).instance_of?(ActiveRecord::Result) }
p ActiveRecord.version.to_s
