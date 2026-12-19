require "active_record"
require "sigfactory/scope_bodies"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items){}
ActiveRecord::Base.connection.create_table(:parts){_1.integer :item_id}
class Item < ActiveRecord::Base
 has_many :parts
end
class Part < ActiveRecord::Base;end
cases=["where(*[])","where(**{})","order(:id).where(*[])","order(:id).where(**{})","where","where(*[{}])","where(nil,*[])","where(*[],id: 1)","where(**{},id:1)","where({})"]
["not(id:1)","missing(:parts)","associated(:parts)"].each do |x|
 ["where","order(:id).where","where(*[])","where(**{})"].each{|k|cases<<"#{k}.#{x}"}
end
cases.each_with_index do |expr,i|
 text="scope :audit#{i}, -> { #{expr} }"
 Item.class_eval(text)
 r=Sigfactory::ScopeBodies.read(text,1,"audit#{i}")
 value=Item.public_send("audit#{i}")
 ok=r.reason.nil? && r.scopes.empty?
 p [expr,ok,value.class.name]
 raise expr if ok && !value.is_a?(ActiveRecord::Relation)
 raise expr if i>=6 && i<10 && !ok
end
