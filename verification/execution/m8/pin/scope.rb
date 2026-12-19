require "active_record"
require "sigfactory/scope_bodies"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:items){}
class Item < ActiveRecord::Base;end
["where(*[])","where(**{})","where","where(id: 1)","false","nil","7","group(:id)","where(*[{}])","where(*[],id:1)","where(nil,*[])","where({})","where(*[*[]])"].each_with_index do |expr,i|
 text="scope :audit#{i}, -> { #{expr} }"
 Item.class_eval(text)
 reading=Sigfactory::ScopeBodies.read(text,1,"audit#{i}")
 value=Item.public_send("audit#{i}")
 if ENV["FIX"]
  expected=[3,4,5,8,9,10,11].include?(i)
  raise expr unless reading.reason.nil? == expected && (!expected || value.is_a?(ActiveRecord::Relation))
 end
 p [expr,reading.reason.nil?,reading.scopes,value.class.name]
end
