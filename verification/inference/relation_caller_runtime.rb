# frozen_string_literal: true
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
proof = JSON.parse(File.read(ARGV.fetch(0)))["proof"].to_h { [_1["method"].last,_1["type"]] }
raise if proof.fetch("from_outside") || proof.fetch("forward")
out = [false,true].map do |loaded|
  if loaded
    customer = Customer.create!(name:"test")
    %i[paid pending paid].each_with_index { |s,i| Order.create!(customer:customer,status:s,total:Money.new(10+i)) }
  end
  paid = Revenue.paid
  groups = Revenue.by_status
  raise unless paid.is_a?(Money) && proof.fetch("paid") == "::Money"
  raise unless groups.is_a?(Hash) && proof.fetch("by_status").start_with?("::Hash[")
  raise unless groups.all? { |k,v| proof["by_status"].include?(k.inspect) && v.is_a?(Money) }
  raise unless paid.cents == (loaded ? 22 : 0)
  raise unless groups.transform_values(&:cents) == (loaded ? {"paid"=>22,"pending"=>11} : {})
  external = [Order.all,Order.group(:status),Order.none].map { Revenue.from_outside(_1).class.name }
  raise unless external == ["Money","Hash","Integer"]
  {loaded:,paid:paid.cents,groups:groups.transform_values(&:cents),external:}
end
p out
if ENV["EXTENDED"] == "1"
  order = Order.first
  order.update!(placed_at:Time.current,note:"x")
  paid = Order.where(status: :paid)
  raise unless paid.sum(:customer_id).is_a?(Customer::Id)
  raise unless paid.count(:id) == 2 && paid.sum { |_order| 1 } == 2
  raise unless paid.maximum(:placed_at).is_a?(ActiveSupport::TimeWithZone)
  grouped = Order.group(:status)
  raise unless grouped.where(note:"x").count == {"paid"=>1}
  raise unless grouped.count(:id) == {"paid"=>2,"pending"=>1}
  raise unless grouped.maximum(:placed_at).fetch("paid").is_a?(ActiveSupport::TimeWithZone)
  raise unless grouped.sum(:customer_id).values.all? { _1.is_a?(Customer::Id) }
end
