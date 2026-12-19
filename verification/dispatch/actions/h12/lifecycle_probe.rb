require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:examples)
class Example < ActiveRecord::Base; end
def check(obj, expected)
  actual=[obj.new_record?,obj.destroyed?,obj.persisted?]
  raise unless [obj.previously_new_record?,obj.previously_persisted?].all?{|v| v==true || v==false}
  raise actual.inspect unless actual==expected
end
obj=Example.new
check(obj,[true,false,false])
obj.save!
check(obj,[false,false,true])
check(obj.dup,[true,false,false])
Example.transaction do
  obj.destroy!
  check(obj,[false,true,false])
  raise ActiveRecord::Rollback
end
check(obj,[false,false,true])
p [Example.allocate.new_record?,Example.allocate.destroyed?]
