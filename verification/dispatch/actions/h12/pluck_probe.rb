require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:entries){|t|t.string :label,null:false;t.integer :count,null:false}
class Entry < ActiveRecord::Base; end
Entry.create!(label:"x",count:2)
scope=Entry.all
raise unless scope.pluck(:label,:count)==[["x",2]]
scope.load
scope.first.count=nil
raise unless scope.pluck(:label,:count)==[["x",nil]]
raise unless Entry.pluck(:label,:count)==[["x",2]]
ActiveRecord::Base.connection.create_table(:events){|t|t.datetime :stamp;t.integer :owner_id,null:false}
class Event < ActiveRecord::Base; end
Event.create!(owner_id:1)
begin
  Event.pluck(:stamp,:owner_id).map{|stamp,id|[stamp.strftime("%Y-%m"),id]}
  raise "NULL accepted"
rescue NoMethodError=>e
  raise unless e.name==:strftime && e.receiver.nil?
end
