# frozen_string_literal: true
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
x = ContextExport.new
raise unless x.customers.empty? && x.notes.empty? && x.ids.empty?
c = Customer.create!(name:"Ada")
Order.create!(customer:c,total:Money.new(41))
raise unless x.customers == [[Money.new(41),c.id]] && x.notes == [[Money.new(41),nil]]
raise unless x.ids == [c.id.value] && x.labels == "HEY"
raise unless [x.untouched,x.replaced,x.from_string,x.empty,x.nullable,x.unread(Object.new)] == [1,"hey",99,1,nil,1]
external = Object.new
raise unless x.external({"field_1"=>external}).equal?(external)
raise unless x.external(Class.new { def to_hash = {field_1:"via hash"} }.new) == "via hash"
raise unless x.unknown(:note) == x.notes && x.unknown(:customer_id) == x.customers
