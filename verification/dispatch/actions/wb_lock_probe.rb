require "active_record"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:parents)
class Parent < ActiveRecord::Base; end
class Rebinding
  def with_lock(&block)
    instance_exec(&block)
  end
end
class Child
  def capture(parent,&block)
    parent.with_lock(&block)
  end
  def run(parent,followed_by)
    capture(parent) do
      moving=[self,*followed_by]
      [self,moving.class,moving.count]
    end
  end
end
child=Child.new
raise unless child.run(Parent.create!,[child])==[child,Array,2]
other=Rebinding.new
raise unless child.run(other,[])==[other,Array,1]
p ActiveRecord.version.to_s
