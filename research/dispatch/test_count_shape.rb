require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:positions){|t|t.integer :bucket}
class Position < ActiveRecord::Base
end
[0,1].each do |n|
  Position.create!(bucket:1) if n==1
  rel=Position.order(:id)
  raise unless rel.count==n && Hash===rel.group(:bucket).count
  p [rel.count,rel.group(:bucket).count]
end
