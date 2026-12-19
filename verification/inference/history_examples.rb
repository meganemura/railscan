# frozen_string_literal: true
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
rows = JSON.parse(File.read(ARGV.first)).fetch("rows")
counts = Hash.new(0)
rows.group_by { _1["fact"]["model"] }.each do |name,items|
  ActiveRecord::Base.transaction do
    if %w[Order LineItem].include?(name)
      [41,42].each do |n|
        Customer.create!(id:n,name:"Ada")
        Order.create!(id:n,customer_id:n) if name == "LineItem"
      end
    end
    record = name.constantize.new
    check = lambda do |stage|
      items.each do |row|
        raw = record.public_send(row["name"])
        type = row["fact"]["reads"].constantize
        pair = row["pair"]
        raise unless !pair || raw.nil? || (Array === raw && raw.size == 2)
        values = pair && raw ? raw : [raw]
        raise [stage,name,row["name"],raw].inspect unless values.all? { _1.nil? || type === _1 }
        counts[[stage,raw.nil? ? :nil : pair ? :pair : :one]] += 1
      end
    end
    check.call(:new)
    extra = {"Customer"=>{name:"Ada"},"LineItem"=>{sku:"book"},"Coupon"=>{percent:2},"GiftCoupon"=>{percent:3}}
    record.assign_attributes(extra.fetch(name,{}))
    assign = lambda do |n|
      items.map { _1["fact"]["column"] }.uniq.each do |col|
        record.public_send("#{col}=",col == "code" ? "sale#{n}" : n)
      end
    end
    assign.call(41)
    check.call(:pending)
    record.save!(validate:false)
    check.call(:saved)
    assign.call(42)
    check.call(:edited)
    record.save!(validate:false)
    check.call(:updated)
    record.reload
    check.call(:reload)
    raise ActiveRecord::Rollback
  end
end
p counts
