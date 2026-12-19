# frozen_string_literal: true
abort unless ENV["RAILS_ENV"] == "test" && ENV["DATABASE_URL"] == "sqlite3::memory:"
require File.expand_path("config/environment")
require File.expand_path("test/support/receipt_printer")
abort unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
customer = Customer.create!(name:"T")
order = customer.orders.create!(status: :paid, placed_at:Time.utc(2020),total:8)
order.line_items.create!(sku:"S",unit_price:3)
[["Order",Order,:total],["LineItem",LineItem,:unit_price]].each do |name,model,col|
  {"rows"=>model.all,"empty"=>model.where("1=0"),"none"=>model.none,
    "group"=>model.group(:id),"group_none"=>model.none.group(:id)}.each do |label,scope|
    values = [scope.sum(col),scope.maximum(col),scope.minimum(col)]
    n = name == "Order" ? 8 : 3
    expected = case label
    when "rows" then [Money.new(n)]*3
    when "empty" then [Money.new(0),nil,nil]
    when "none" then [0,nil,nil]
    when "group"
      raise unless values.all? { Hash === _1 && _1.values == [Money.new(n)] }
      values
    when "group_none" then [{},{},{}]
    end
    raise unless values == expected
    p [name,label,values.map(&:class)]
  end
end
raise unless Coupon.new.orders.paid_total == 0
raise unless Checkout.new(customer).largest == Money.new(8)
raise unless Checkout.new(Customer.new).largest.nil?
order.total = nil
raise unless order.total.nil? && Checkout.new(customer).largest == Money.new(8)
puts "In-memory nil and stored Money distinguished"
