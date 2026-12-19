require "active_record"
require "action_controller"
require_relative "writer_guard"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:examples){|t|t.text :field,null:false}
class Example < ActiveRecord::Base; end
r=Example.new
g=WriterGuard.new(Example,:field)
raise unless g.status(r)==:active
[nil,false,42,["x"],ActionController::Parameters.new(x:1)].each do |v|
  raise unless r.public_send(:field=,v).equal?(v) && (r.field=v).equal?(v)
  p [v.class,r.field.class]
end
r.field=nil
raise unless r.field.nil?
Example.prepend(Module.new{def field=(value); super; :other; end})
raise unless g.status(r)==:lookup && (r.field=42)==42 && r.public_send(:field=,42)==:other
