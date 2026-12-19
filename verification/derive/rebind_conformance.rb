# frozen_string_literal: true
# Use only a disposable, in-memory shop.
abort unless ENV["RAILS_ENV"] == "test" && ENV["DATABASE_URL"] == "sqlite3::memory:"
require File.expand_path("config/environment")
require File.expand_path("test/support/receipt_printer")
abort unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
raise unless Order.new.id.nil? && Order.new(total:nil).total.nil? && LineItem.new.unit_price.nil?
raise unless Order.new.total.is_a?(Money)
person = Customer.create!(name:"T")
first = person.orders.create!(placed_at:Time.utc(2020),total:5,status: :paid)
second = person.orders.create!(placed_at:Time.utc(2021),total:6,status: :paid)
raise unless Order.find(first.id).total.cents == 5
printer = ReceiptPrinter.new
fresh = Order.new(customer:Customer.new(name:"New"))
raise unless fresh.customer.last_order.nil? && printer.latest(fresh) == []
second.line_items.create!(sku:"sku",unit_price:1)
raise unless first.customer.last_order.id == second.id
raise unless printer.latest(first) == ["SKU"]
puts "Nullable fresh reads, default, persisted read and both association branches checked."
