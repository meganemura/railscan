require "active_record"
require_relative "writer_guard"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:events){|t|t.string :body; t.string :title}
class Event < ActiveRecord::Base; end
class History < ActiveRecord::Base
  self.table_name="events"
end
instances=[Event.new,History.new]
guards=instances.product(%w[body title]).map{|r,n|[r,WriterGuard.new(r.class,n)]}
check=lambda do |expected|
  statuses=guards.map{|r,g|g.status(r)}
  raise statuses.inspect unless statuses==expected
  p statuses
end
check.call(%i[active active active active])
Event.prepend(Module.new{def body=(v); super; :changed; end})
check.call(%i[lookup active active active])
instances.last.define_singleton_method(:title=){|v| :local}
check.call(%i[lookup active active singleton])
Event.prepend(Module.new{def _write_attribute(*args); super; end})
check.call(%i[lookup lookup active singleton])
ActiveModel::AttributeSet.prepend(Module.new{def write_from_user(*args);super;end})
check.call(%i[lookup lookup lookup lookup])
