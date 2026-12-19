# frozen_string_literal: true
abort unless ENV["RAILS_ENV"] == "test" && ENV["DATABASE_URL"] == "sqlite3::memory:"
require File.expand_path("config/environment")
require File.expand_path("test/support/receipt_printer")
abort unless ActiveRecord::Base.connection_db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
[Order,Customer,Comment,Coupon,GiftCoupon,LineItem,Tracking::Scan,Tracking::Shipment].each do |model|
  record = model.new
  raise unless record.id.nil?
  record.id = 7
  raise unless record.id == record[model.primary_key]
  p [model.name,record.id.class]
  record.id = nil
  raise unless record.id.nil?
end
# Separate synthetic witness, no real application loaded.
ActiveRecord::Schema.define do
  create_table :key_examples do |t|
    t.string :key
  end
end
class KeyExample < ActiveRecord::Base
  self.primary_key = "key"
end
x = KeyExample.new
x._write_attribute("id",7)
x.key = ""
raise unless x.id == "" && x.attributes.fetch("id") == 7
x.key = nil
raise unless x.id.nil? && x.attributes.fetch("id") == 7
puts "Distinct id and primary key"
