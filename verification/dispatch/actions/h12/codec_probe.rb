require "active_record"
require "activerecord-typedstore"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:samples) do |t|
  t.text :settings
  t.text :body
  t.json :data
  t.decimal :amount,precision:10,scale:2
  t.float :weight
  t.date :day
end
class Sample < ActiveRecord::Base
  typed_store :settings do |s|
    s.string :color
  end
  def body = raise("reader reached")
end
x=Sample.new(color:"red",body:"safe",data:{x:1},amount:"3.50",weight:"1.1",day:"2026-01-01")
{body:String,settings:String,data:String,amount:BigDecimal,weight:Float,day:Date}.each do |name,type|
  value=x.public_send("#{name}_for_database")
  raise [name,value].inspect unless value.is_a?(type)
end
p x.settings_for_database
