# frozen_string_literal: true
abort unless ENV["RAILS_ENV"] == "test" && ENV["DATABASE_URL"] == "sqlite3::memory:"
require File.expand_path("config/environment")
require File.expand_path("test/support/receipt_printer")
abort unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
raise unless LineItem.new.unit_price.nil?
def observe(order)
  value = Payments::CardCharge.new(order).amount
  raise unless value == order.total
  results = [-> { order.summary }, -> { ReceiptPrinter.new.lines(order) }].map do |call|
    begin
      r = call.call
      raise unless value
      r
    rescue NoMethodError => e
      raise unless !value && e.receiver.nil? && e.name == :cents
      e.backtrace_locations.first.then { |l| [File.basename(l.path),l.lineno,e.name] }
    end
  end
  if value
    raise unless results.first.is_a?(String) && results.last.is_a?(Array) &&
      results.last.all? { String === _1 } && results.last.last == value.cents.to_s
  end
  p [value.class,results]
end
observe(Order.new(total:nil))
observe(Order.new(total:7))
saved = Customer.create!(name:"T").orders.create!(placed_at:Time.utc(2020),total:5,status: :paid)
saved.line_items.create!(sku:"sku",quantity:1,unit_price:1)
observe(saved)
saved.total = nil
observe(saved)
