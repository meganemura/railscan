# frozen_string_literal: true
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
customer = Customer.create!(name:"proof")
order = Order.create!(customer:customer,total:Money.new(42))
order.line_items.create!(sku:"first",unit_price:Money.new(42))
[123, "ready", nil].each do |cursor|
  input = ENV["VARIANTS"] == "1" && cursor == "ready" ? {trace:cursor,customer:} : {customer:,cursor:}
  input[:account] = {customer:input.delete(:customer)} if ENV["NESTED"] == "1"
  serialized = ActiveJob::Arguments.serialize([input])
  restored = ActiveJob::Arguments.deserialize(serialized).fetch(0)
  raise unless restored.keys.sort == input.keys.sort && restored.fetch(input.key?(:trace) ? :trace : :cursor) == cursor
  record = ENV["NESTED"] == "1" ? restored.fetch(:account) : restored
  raise unless record[:customer].is_a?(Customer) && record[:customer].id == customer.id
  raise unless ExportJob.new.perform(restored) == ["FIRST"]
end
puts "symbol keys, GlobalID and 3 payloads"
