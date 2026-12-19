require "active_record"
require "active_record/typed_store"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probe_accounts){|t| t.text :settings}
class ProbeAccount < ActiveRecord::Base
  typed_store :settings do |s|
    s.boolean :alerts, default: false
  end
end
x=ProbeAccount.new
method=x.public_method(:alerts?)
p [method.owner,method.source_location,method.parameters,x.method(:attribute?).owner]
raise unless [true,false,nil].map{|v|x.alerts=v;x.alerts? }==[true,false,false]
shadow=Module.new{def alerts?; :other; end}
ProbeAccount.prepend(shadow)
raise unless x.alerts? == :other && x.method(:alerts?).owner==shadow
